import 'dart:math' as math;
import 'dart:ui';

import 'bisindo_word.dart';
import 'recognition_models.dart';

enum HandPoseType {
  openPalm,
  flatPalm,
  fist,
  pointIndex,
  hookIndex,
  twoFingers,
  cShape,
  graspClose,
  fPinch,
}

enum SignAnchorZone {
  besideHead,
  forehead,
  chin,
  chest,
  neutralFront,
}

class HandKeyframe3D {
  final double progress;
  final Offset primaryOffset;
  final HandPoseType primaryPose;
  final double primaryPitch;
  final double primaryYaw;
  final double primaryRoll;
  final Offset? secondaryOffset;
  final HandPoseType? secondaryPose;
  final double secondaryPitch;
  final double secondaryYaw;
  final double secondaryRoll;

  const HandKeyframe3D({
    required this.progress,
    required this.primaryOffset,
    required this.primaryPose,
    this.primaryPitch = 0.0,
    this.primaryYaw = 0.0,
    this.primaryRoll = 0.0,
    this.secondaryOffset,
    this.secondaryPose,
    this.secondaryPitch = 0.0,
    this.secondaryYaw = 0.0,
    this.secondaryRoll = 0.0,
  });
}

class Sign3DChoreography {
  final String wordId;
  final int handsRequired;
  final HandPoseType primaryPose;
  final SignAnchorZone anchorZone;
  final List<bool> expectedExtendedFingers; // [thumb, index, middle, ring, pinky]
  final List<HandKeyframe3D> keyframes;
  final double headNodAmp;
  final double headShakeAmp;

  const Sign3DChoreography({
    required this.wordId,
    required this.handsRequired,
    required this.primaryPose,
    required this.anchorZone,
    required this.expectedExtendedFingers,
    required this.keyframes,
    this.headNodAmp = 0.0,
    this.headShakeAmp = 0.0,
  });
}

class _PoseAngles {
  // Curls in radians per finger [MCP, PIP, DIP] where 0 = extended, 1.55 = curled
  final List<double> thumb;
  final List<double> index;
  final List<double> middle;
  final List<double> ring;
  final List<double> pinky;
  final double spread;

  const _PoseAngles({
    required this.thumb,
    required this.index,
    required this.middle,
    required this.ring,
    required this.pinky,
    this.spread = 0.14,
  });
}

class Hand3DKinematics {
  static _PoseAngles _anglesForPose(HandPoseType pose) {
    switch (pose) {
      case HandPoseType.openPalm:
        return const _PoseAngles(
          thumb: [0.22, 0.12, 0.08],
          index: [0.06, 0.08, 0.05],
          middle: [0.05, 0.07, 0.05],
          ring: [0.07, 0.09, 0.06],
          pinky: [0.08, 0.10, 0.06],
          spread: 0.22,
        );
      case HandPoseType.flatPalm:
        return const _PoseAngles(
          thumb: [0.35, 0.20, 0.12],
          index: [0.08, 0.06, 0.04],
          middle: [0.08, 0.06, 0.04],
          ring: [0.09, 0.07, 0.04],
          pinky: [0.10, 0.08, 0.05],
          spread: 0.05,
        );
      case HandPoseType.fist:
        return const _PoseAngles(
          thumb: [0.65, 0.85, 0.65],
          index: [1.35, 1.55, 1.10],
          middle: [1.40, 1.60, 1.15],
          ring: [1.40, 1.60, 1.15],
          pinky: [1.35, 1.55, 1.10],
          spread: 0.04,
        );
      case HandPoseType.pointIndex:
        return const _PoseAngles(
          thumb: [0.60, 0.78, 0.55],
          index: [0.05, 0.06, 0.04],
          middle: [1.38, 1.55, 1.10],
          ring: [1.42, 1.58, 1.10],
          pinky: [1.42, 1.58, 1.10],
          spread: 0.06,
        );
      case HandPoseType.hookIndex:
        return const _PoseAngles(
          thumb: [0.62, 0.80, 0.55],
          index: [0.55, 1.15, 0.95],
          middle: [1.40, 1.58, 1.10],
          ring: [1.42, 1.60, 1.12],
          pinky: [1.42, 1.60, 1.12],
          spread: 0.05,
        );
      case HandPoseType.twoFingers:
        return const _PoseAngles(
          thumb: [0.62, 0.80, 0.55],
          index: [0.05, 0.06, 0.04],
          middle: [0.06, 0.07, 0.05],
          ring: [1.42, 1.58, 1.10],
          pinky: [1.42, 1.58, 1.10],
          spread: 0.16,
        );
      case HandPoseType.cShape:
        return const _PoseAngles(
          thumb: [0.30, 0.55, 0.45],
          index: [0.65, 0.80, 0.60],
          middle: [0.70, 0.82, 0.62],
          ring: [0.74, 0.86, 0.65],
          pinky: [0.78, 0.88, 0.65],
          spread: 0.07,
        );
      case HandPoseType.graspClose:
        return const _PoseAngles(
          thumb: [0.48, 0.65, 0.50],
          index: [0.95, 1.10, 0.85],
          middle: [0.98, 1.12, 0.88],
          ring: [1.02, 1.15, 0.90],
          pinky: [1.05, 1.18, 0.92],
          spread: 0.08,
        );
      case HandPoseType.fPinch:
        return const _PoseAngles(
          thumb: [0.58, 0.42, 0.32],
          index: [0.88, 0.95, 0.78],
          middle: [0.05, 0.06, 0.04],
          ring: [0.06, 0.07, 0.05],
          pinky: [0.07, 0.08, 0.06],
          spread: 0.14,
        );
    }
  }

  static List<bool> expectedFingersForPose(HandPoseType pose) {
    switch (pose) {
      case HandPoseType.openPalm:
      case HandPoseType.flatPalm:
        return const [true, true, true, true, true];
      case HandPoseType.fist:
      case HandPoseType.graspClose:
        return const [false, false, false, false, false];
      case HandPoseType.pointIndex:
      case HandPoseType.hookIndex:
        return const [false, true, false, false, false];
      case HandPoseType.twoFingers:
        return const [false, true, true, false, false];
      case HandPoseType.cShape:
        return const [true, true, true, false, false];
      case HandPoseType.fPinch:
        return const [false, false, true, true, true];
    }
  }

  /// Generates 21 normalized 3D hand landmarks anchored around [wristAnchor]
  /// in canvas coordinates `(0..1, 0..1)` with realistic 3D finger articulation.
  static List<HandLandmark3D> buildHand({
    required HandPoseType pose,
    required Offset wristAnchor,
    double scale = 0.24,
    bool isRightHand = true,
    double pitch = 0.0,
    double yaw = 0.0,
    double roll = 0.0,
  }) {
    final angles = _anglesForPose(pose);
    final dirSign = isRightHand ? -1.0 : 1.0;

    final localPoints = <List<double>>[];
    // 0: Wrist
    localPoints.add([0.0, 0.0, 0.0]);

    // Thumb chain (1..4)
    final tBaseX = dirSign * 0.16;
    final tBaseY = -0.14;
    final tLen = [0.16, 0.16, 0.13];
    var tx = tBaseX;
    var ty = tBaseY;
    var tz = -0.04;
    var tPitch = 0.22;
    final tSplay = dirSign * (0.48 + angles.spread * 0.6);
    for (var i = 0; i < 3; i++) {
      if (i == 0) {
        localPoints.add([tx, ty, tz]);
      }
      tPitch += angles.thumb[i];
      final horiz = tLen[i] * math.cos(tPitch * 0.65);
      tx += math.sin(tSplay) * horiz * (i == 0 ? 1.0 : 0.72);
      ty -= math.cos(tSplay * 0.7) * horiz;
      tz -= math.sin(tPitch) * tLen[i] * 0.75;
      localPoints.add([tx, ty, tz]);
    }

    // Index, Middle, Ring, Pinky (4 joints each = 16 landmarks)
    final fingerSpecs = [
      (
        mcpX: dirSign * 0.15,
        mcpY: -0.45,
        splay: dirSign * angles.spread * 1.1,
        lengths: [0.17, 0.13, 0.10],
        curls: angles.index,
      ),
      (
        mcpX: dirSign * 0.01,
        mcpY: -0.48,
        splay: dirSign * angles.spread * 0.15,
        lengths: [0.19, 0.15, 0.11],
        curls: angles.middle,
      ),
      (
        mcpX: -dirSign * 0.13,
        mcpY: -0.45,
        splay: -dirSign * angles.spread * 0.45,
        lengths: [0.17, 0.14, 0.10],
        curls: angles.ring,
      ),
      (
        mcpX: -dirSign * 0.26,
        mcpY: -0.40,
        splay: -dirSign * angles.spread * 1.15,
        lengths: [0.14, 0.10, 0.08],
        curls: angles.pinky,
      ),
    ];

    for (final spec in fingerSpecs) {
      var fx = spec.mcpX;
      var fy = spec.mcpY;
      var fz = 0.0;
      localPoints.add([fx, fy, fz]);
      var accPitch = 0.0;
      for (var seg = 0; seg < 3; seg++) {
        accPitch += spec.curls[seg];
        final len = spec.lengths[seg];
        final planar = len * math.cos(accPitch);
        fx += math.sin(spec.splay) * planar;
        fy -= math.cos(spec.splay) * planar;
        fz -= len * math.sin(accPitch);
        localPoints.add([fx, fy, fz]);
      }
    }

    // Apply 3D Euler rotations (pitch around X, yaw around Y, roll around Z)
    final cp = math.cos(pitch);
    final sp = math.sin(pitch);
    final cy = math.cos(yaw);
    final sy = math.sin(yaw);
    final cr = math.cos(roll);
    final sr = math.sin(roll);

    return localPoints.map((pt) {
      var x = pt[0];
      var y = pt[1];
      var z = pt[2];

      // Rotate X (pitch)
      final y1 = y * cp - z * sp;
      final z1 = y * sp + z * cp;
      y = y1;
      z = z1;

      // Rotate Y (yaw)
      final x2 = x * cy + z * sy;
      final z2 = -x * sy + z * cy;
      x = x2;
      z = z2;

      // Rotate Z (roll)
      final x3 = x * cr - y * sr;
      final y3 = x * sr + y * cr;

      return HandLandmark3D(
        wristAnchor.dx + x3 * scale,
        wristAnchor.dy + y3 * scale,
        z * scale,
      );
    }).toList(growable: false);
  }

  static List<HandLandmark3D> lerpHand(
    List<HandLandmark3D> a,
    List<HandLandmark3D> b,
    double t,
  ) {
    final len = math.min(a.length, b.length);
    return List<HandLandmark3D>.generate(len, (i) {
      return HandLandmark3D(
        a[i].x + (b[i].x - a[i].x) * t,
        a[i].y + (b[i].y - a[i].y) * t,
        a[i].z + (b[i].z - a[i].z) * t,
      );
    }, growable: false);
  }

  static List<List<HandLandmark3D>> sampleChoreography(
    Sign3DChoreography choreo,
    double progress, {
    double scale = 0.25,
  }) {
    final frames = choreo.keyframes;
    if (frames.isEmpty) return const [];
    final p = progress.clamp(0.0, 1.0);

    var aIdx = 0;
    var bIdx = 0;
    var localT = 0.0;
    if (frames.length == 1) {
      localT = 0.0;
    } else {
      for (var i = 0; i < frames.length - 1; i++) {
        if (p >= frames[i].progress && p <= frames[i + 1].progress) {
          aIdx = i;
          bIdx = i + 1;
          final span = math.max(
            0.0001,
            frames[bIdx].progress - frames[aIdx].progress,
          );
          localT = Curves.easeInOutCubic((p - frames[aIdx].progress) / span);
          break;
        }
      }
      if (p > frames.last.progress) {
        aIdx = frames.length - 1;
        bIdx = frames.length - 1;
      }
    }

    final ka = frames[aIdx];
    final kb = frames[bIdx];

    final hand1A = buildHand(
      pose: ka.primaryPose,
      wristAnchor: ka.primaryOffset,
      scale: scale,
      isRightHand: true,
      pitch: ka.primaryPitch,
      yaw: ka.primaryYaw,
      roll: ka.primaryRoll,
    );
    final hand1B = buildHand(
      pose: kb.primaryPose,
      wristAnchor: kb.primaryOffset,
      scale: scale,
      isRightHand: true,
      pitch: kb.primaryPitch,
      yaw: kb.primaryYaw,
      roll: kb.primaryRoll,
    );
    final hand1 = lerpHand(hand1A, hand1B, localT);

    if (choreo.handsRequired >= 2 &&
        ka.secondaryOffset != null &&
        kb.secondaryOffset != null) {
      final hand2A = buildHand(
        pose: ka.secondaryPose ?? ka.primaryPose,
        wristAnchor: ka.secondaryOffset!,
        scale: scale,
        isRightHand: false,
        pitch: ka.secondaryPitch,
        yaw: ka.secondaryYaw,
        roll: ka.secondaryRoll,
      );
      final hand2B = buildHand(
        pose: kb.secondaryPose ?? kb.primaryPose,
        wristAnchor: kb.secondaryOffset!,
        scale: scale,
        isRightHand: false,
        pitch: kb.secondaryPitch,
        yaw: kb.secondaryYaw,
        roll: kb.secondaryRoll,
      );
      final hand2 = lerpHand(hand2A, hand2B, localT);
      return [hand1, hand2];
    }

    return [hand1];
  }
}

class Curves {
  static double easeInOutCubic(double t) {
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;
    return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }
}

class BisindoChoreographies {
  static Sign3DChoreography forWord(BisindoWord word) {
    if (word.signSystemId != 'bisindo') {
      final sysOverride = _systemOverrides[word.signSystemId]?[word.conceptId];
      if (sysOverride != null) return sysOverride;
    }
    return _catalog[word.conceptId] ?? _fallbackForWord(word);
  }

  static const Map<String, Map<String, Sign3DChoreography>> _systemOverrides = {
    'asl': {
      'halo': Sign3DChoreography(
        wordId: 'halo',
        handsRequired: 1,
        primaryPose: HandPoseType.flatPalm,
        anchorZone: SignAnchorZone.forehead,
        expectedExtendedFingers: [true, true, true, true, true],
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.56, 0.28),
            primaryPose: HandPoseType.flatPalm,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.74, 0.32),
            primaryPose: HandPoseType.flatPalm,
          ),
        ],
      ),
      'permisi': Sign3DChoreography(
        wordId: 'permisi',
        handsRequired: 2,
        primaryPose: HandPoseType.flatPalm,
        anchorZone: SignAnchorZone.chest,
        expectedExtendedFingers: [true, true, true, true, true],
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.46, 0.58),
            primaryPose: HandPoseType.flatPalm,
            secondaryOffset: Offset(0.44, 0.62),
            secondaryPose: HandPoseType.flatPalm,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.62, 0.54),
            primaryPose: HandPoseType.flatPalm,
            secondaryOffset: Offset(0.44, 0.62),
            secondaryPose: HandPoseType.flatPalm,
          ),
        ],
      ),
      'keluarga': Sign3DChoreography(
        wordId: 'keluarga',
        handsRequired: 2,
        primaryPose: HandPoseType.fPinch,
        anchorZone: SignAnchorZone.chest,
        expectedExtendedFingers: [false, false, true, true, true],
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.54, 0.52),
            primaryPose: HandPoseType.fPinch,
            secondaryOffset: Offset(0.46, 0.52),
            secondaryPose: HandPoseType.fPinch,
          ),
          HandKeyframe3D(
            progress: 0.5,
            primaryOffset: Offset(0.70, 0.56),
            primaryPose: HandPoseType.fPinch,
            secondaryOffset: Offset(0.30, 0.56),
            secondaryPose: HandPoseType.fPinch,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.56, 0.64),
            primaryPose: HandPoseType.fPinch,
            secondaryOffset: Offset(0.44, 0.64),
            secondaryPose: HandPoseType.fPinch,
          ),
        ],
      ),
      'berangkat': Sign3DChoreography(
        wordId: 'berangkat',
        handsRequired: 2,
        primaryPose: HandPoseType.pointIndex,
        anchorZone: SignAnchorZone.neutralFront,
        expectedExtendedFingers: [false, true, false, false, false],
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.56, 0.58),
            primaryPose: HandPoseType.pointIndex,
            secondaryOffset: Offset(0.44, 0.58),
            secondaryPose: HandPoseType.pointIndex,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.68, 0.44),
            primaryPose: HandPoseType.pointIndex,
            secondaryOffset: Offset(0.32, 0.44),
            secondaryPose: HandPoseType.pointIndex,
          ),
        ],
      ),
      'datang': Sign3DChoreography(
        wordId: 'datang',
        handsRequired: 2,
        primaryPose: HandPoseType.pointIndex,
        anchorZone: SignAnchorZone.neutralFront,
        expectedExtendedFingers: [false, true, false, false, false],
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.68, 0.44),
            primaryPose: HandPoseType.pointIndex,
            secondaryOffset: Offset(0.32, 0.44),
            secondaryPose: HandPoseType.pointIndex,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.56, 0.58),
            primaryPose: HandPoseType.pointIndex,
            secondaryOffset: Offset(0.44, 0.58),
            secondaryPose: HandPoseType.pointIndex,
          ),
        ],
      ),
    },
    'bim': {
      'maaf': Sign3DChoreography(
        wordId: 'maaf',
        handsRequired: 2,
        primaryPose: HandPoseType.flatPalm,
        anchorZone: SignAnchorZone.chest,
        expectedExtendedFingers: [true, true, true, true, true],
        headNodAmp: 0.14,
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.52, 0.54),
            primaryPose: HandPoseType.flatPalm,
            secondaryOffset: Offset(0.48, 0.54),
            secondaryPose: HandPoseType.flatPalm,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.52, 0.54),
            primaryPose: HandPoseType.flatPalm,
            secondaryOffset: Offset(0.48, 0.54),
            secondaryPose: HandPoseType.flatPalm,
          ),
        ],
      ),
      'permisi': Sign3DChoreography(
        wordId: 'permisi',
        handsRequired: 2,
        primaryPose: HandPoseType.flatPalm,
        anchorZone: SignAnchorZone.chest,
        expectedExtendedFingers: [true, true, true, true, true],
        headNodAmp: 0.14,
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.56, 0.60),
            primaryPose: HandPoseType.flatPalm,
            secondaryOffset: Offset(0.44, 0.60),
            secondaryPose: HandPoseType.flatPalm,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.56, 0.48),
            primaryPose: HandPoseType.flatPalm,
            secondaryOffset: Offset(0.44, 0.48),
            secondaryPose: HandPoseType.flatPalm,
          ),
        ],
      ),
      'keluarga': Sign3DChoreography(
        wordId: 'keluarga',
        handsRequired: 2,
        primaryPose: HandPoseType.fPinch,
        anchorZone: SignAnchorZone.chest,
        expectedExtendedFingers: [false, false, true, true, true],
        keyframes: [
          HandKeyframe3D(
            progress: 0.0,
            primaryOffset: Offset(0.54, 0.52),
            primaryPose: HandPoseType.fPinch,
            secondaryOffset: Offset(0.46, 0.52),
            secondaryPose: HandPoseType.fPinch,
          ),
          HandKeyframe3D(
            progress: 1.0,
            primaryOffset: Offset(0.56, 0.64),
            primaryPose: HandPoseType.fPinch,
            secondaryOffset: Offset(0.44, 0.64),
            secondaryPose: HandPoseType.fPinch,
          ),
        ],
      ),
    },
  };

  static Sign3DChoreography _fallbackForWord(BisindoWord word) {
    final pts = word.trajectoryPoints;
    final p0 = pts.isNotEmpty ? pts.first : const Offset(0.45, 0.62);
    final p1 = pts.length >= 2 ? pts[pts.length ~/ 2] : const Offset(0.55, 0.54);
    final p2 = pts.isNotEmpty ? pts.last : const Offset(0.62, 0.62);

    return Sign3DChoreography(
      wordId: word.id,
      handsRequired: word.handsRequired,
      primaryPose: HandPoseType.openPalm,
      anchorZone: SignAnchorZone.neutralFront,
      expectedExtendedFingers: const [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: p0,
          primaryPose: HandPoseType.openPalm,
          secondaryOffset:
              word.handsRequired >= 2 ? Offset(1.0 - p0.dx, p0.dy) : null,
          secondaryPose: word.handsRequired >= 2 ? HandPoseType.openPalm : null,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: p1,
          primaryPose: HandPoseType.openPalm,
          primaryRoll: 0.16,
          secondaryOffset:
              word.handsRequired >= 2 ? Offset(1.0 - p1.dx, p1.dy) : null,
          secondaryPose: word.handsRequired >= 2 ? HandPoseType.openPalm : null,
          secondaryRoll: -0.16,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: p2,
          primaryPose: HandPoseType.openPalm,
          secondaryOffset:
              word.handsRequired >= 2 ? Offset(1.0 - p2.dx, p2.dy) : null,
          secondaryPose: word.handsRequired >= 2 ? HandPoseType.openPalm : null,
        ),
      ],
    );
  }

  static const Map<String, Sign3DChoreography> _catalog = {
    'halo': Sign3DChoreography(
      wordId: 'halo',
      handsRequired: 1,
      primaryPose: HandPoseType.openPalm,
      anchorZone: SignAnchorZone.besideHead,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.66, 0.44),
          primaryPose: HandPoseType.openPalm,
          primaryRoll: -0.28,
        ),
        HandKeyframe3D(
          progress: 0.35,
          primaryOffset: Offset(0.76, 0.41),
          primaryPose: HandPoseType.openPalm,
          primaryRoll: 0.28,
        ),
        HandKeyframe3D(
          progress: 0.70,
          primaryOffset: Offset(0.66, 0.44),
          primaryPose: HandPoseType.openPalm,
          primaryRoll: -0.25,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.75, 0.41),
          primaryPose: HandPoseType.openPalm,
          primaryRoll: 0.24,
        ),
      ],
    ),
    'terima_kasih': Sign3DChoreography(
      wordId: 'terima_kasih',
      handsRequired: 1,
      primaryPose: HandPoseType.flatPalm,
      anchorZone: SignAnchorZone.chin,
      expectedExtendedFingers: [true, true, true, true, true],
      headNodAmp: 0.25,
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.52, 0.40),
          primaryPose: HandPoseType.flatPalm,
          primaryPitch: 0.25,
          primaryYaw: -0.25,
        ),
        HandKeyframe3D(
          progress: 0.55,
          primaryOffset: Offset(0.58, 0.56),
          primaryPose: HandPoseType.flatPalm,
          primaryPitch: 0.85,
          primaryYaw: -0.15,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.54, 0.44),
          primaryPose: HandPoseType.flatPalm,
          primaryPitch: 0.35,
        ),
      ],
    ),
    'maaf': Sign3DChoreography(
      wordId: 'maaf',
      handsRequired: 1,
      primaryPose: HandPoseType.fist,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, false, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.50, 0.66),
          primaryPose: HandPoseType.fist,
          primaryYaw: 0.35,
        ),
        HandKeyframe3D(
          progress: 0.33,
          primaryOffset: Offset(0.58, 0.59),
          primaryPose: HandPoseType.fist,
          primaryYaw: 0.25,
          primaryRoll: 0.2,
        ),
        HandKeyframe3D(
          progress: 0.66,
          primaryOffset: Offset(0.46, 0.57),
          primaryPose: HandPoseType.fist,
          primaryYaw: 0.35,
          primaryRoll: -0.15,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.50, 0.66),
          primaryPose: HandPoseType.fist,
          primaryYaw: 0.35,
        ),
      ],
    ),
    'permisi': Sign3DChoreography(
      wordId: 'permisi',
      handsRequired: 1,
      primaryPose: HandPoseType.flatPalm,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.36, 0.64),
          primaryPose: HandPoseType.flatPalm,
          primaryYaw: 0.85,
          primaryRoll: 0.15,
        ),
        HandKeyframe3D(
          progress: 0.6,
          primaryOffset: Offset(0.66, 0.56),
          primaryPose: HandPoseType.flatPalm,
          primaryYaw: 0.65,
          primaryPitch: 0.25,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.70, 0.54),
          primaryPose: HandPoseType.flatPalm,
          primaryYaw: 0.55,
        ),
      ],
    ),
    'tolong': Sign3DChoreography(
      wordId: 'tolong',
      handsRequired: 2,
      primaryPose: HandPoseType.fist,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, false, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.52, 0.66),
          primaryPose: HandPoseType.fist,
          primaryYaw: -0.4,
          secondaryOffset: Offset(0.48, 0.72),
          secondaryPose: HandPoseType.flatPalm,
          secondaryPitch: 1.05,
        ),
        HandKeyframe3D(
          progress: 0.65,
          primaryOffset: Offset(0.52, 0.48),
          primaryPose: HandPoseType.fist,
          primaryYaw: -0.4,
          secondaryOffset: Offset(0.48, 0.54),
          secondaryPose: HandPoseType.flatPalm,
          secondaryPitch: 1.05,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.52, 0.45),
          primaryPose: HandPoseType.fist,
          secondaryOffset: Offset(0.48, 0.51),
          secondaryPose: HandPoseType.flatPalm,
          secondaryPitch: 1.05,
        ),
      ],
    ),
    'pagi': Sign3DChoreography(
      wordId: 'pagi',
      handsRequired: 2,
      primaryPose: HandPoseType.openPalm,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.58, 0.68),
          primaryPose: HandPoseType.openPalm,
          primaryRoll: 0.25,
          secondaryOffset: Offset(0.40, 0.70),
          secondaryPose: HandPoseType.flatPalm,
          secondaryRoll: -1.35,
        ),
        HandKeyframe3D(
          progress: 0.65,
          primaryOffset: Offset(0.54, 0.46),
          primaryPose: HandPoseType.openPalm,
          primaryRoll: 0.05,
          secondaryOffset: Offset(0.40, 0.70),
          secondaryPose: HandPoseType.flatPalm,
          secondaryRoll: -1.35,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.54, 0.44),
          primaryPose: HandPoseType.openPalm,
          secondaryOffset: Offset(0.40, 0.70),
          secondaryPose: HandPoseType.flatPalm,
          secondaryRoll: -1.35,
        ),
      ],
    ),
    'saya': Sign3DChoreography(
      wordId: 'saya',
      handsRequired: 1,
      primaryPose: HandPoseType.pointIndex,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, true, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.58, 0.60),
          primaryPose: HandPoseType.pointIndex,
          primaryPitch: -0.4,
          primaryYaw: 0.7,
        ),
        HandKeyframe3D(
          progress: 0.55,
          primaryOffset: Offset(0.50, 0.64),
          primaryPose: HandPoseType.pointIndex,
          primaryPitch: -0.65,
          primaryYaw: 0.9,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.52, 0.62),
          primaryPose: HandPoseType.pointIndex,
          primaryPitch: -0.5,
          primaryYaw: 0.8,
        ),
      ],
    ),
    'teman': Sign3DChoreography(
      wordId: 'teman',
      handsRequired: 2,
      primaryPose: HandPoseType.hookIndex,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, true, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.57, 0.60),
          primaryPose: HandPoseType.hookIndex,
          primaryYaw: 0.85,
          secondaryOffset: Offset(0.43, 0.62),
          secondaryPose: HandPoseType.hookIndex,
          secondaryYaw: -0.85,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.51, 0.58),
          primaryPose: HandPoseType.hookIndex,
          primaryYaw: 0.65,
          primaryRoll: -0.35,
          secondaryOffset: Offset(0.49, 0.60),
          secondaryPose: HandPoseType.hookIndex,
          secondaryYaw: -0.65,
          secondaryRoll: 0.35,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.56, 0.60),
          primaryPose: HandPoseType.hookIndex,
          primaryYaw: 0.85,
          secondaryOffset: Offset(0.44, 0.62),
          secondaryPose: HandPoseType.hookIndex,
          secondaryYaw: -0.85,
        ),
      ],
    ),
    'keluarga': Sign3DChoreography(
      wordId: 'keluarga',
      handsRequired: 2,
      primaryPose: HandPoseType.twoFingers,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, true, true, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.54, 0.56),
          primaryPose: HandPoseType.twoFingers,
          primaryRoll: -0.2,
          secondaryOffset: Offset(0.46, 0.56),
          secondaryPose: HandPoseType.twoFingers,
          secondaryRoll: 0.2,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.68, 0.62),
          primaryPose: HandPoseType.twoFingers,
          primaryYaw: 0.45,
          secondaryOffset: Offset(0.32, 0.62),
          secondaryPose: HandPoseType.twoFingers,
          secondaryYaw: -0.45,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.53, 0.68),
          primaryPose: HandPoseType.twoFingers,
          primaryYaw: 0.75,
          secondaryOffset: Offset(0.47, 0.68),
          secondaryPose: HandPoseType.twoFingers,
          secondaryYaw: -0.75,
        ),
      ],
    ),
    'ibu': Sign3DChoreography(
      wordId: 'ibu',
      handsRequired: 1,
      primaryPose: HandPoseType.openPalm,
      anchorZone: SignAnchorZone.chin,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.62, 0.48),
          primaryPose: HandPoseType.openPalm,
          primaryYaw: 0.65,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.53, 0.40),
          primaryPose: HandPoseType.openPalm,
          primaryYaw: 0.80,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.53, 0.40),
          primaryPose: HandPoseType.openPalm,
          primaryYaw: 0.80,
        ),
      ],
    ),
    'ayah': Sign3DChoreography(
      wordId: 'ayah',
      handsRequired: 1,
      primaryPose: HandPoseType.openPalm,
      anchorZone: SignAnchorZone.forehead,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.62, 0.36),
          primaryPose: HandPoseType.openPalm,
          primaryYaw: 0.65,
        ),
        HandKeyframe3D(
          progress: 0.55,
          primaryOffset: Offset(0.53, 0.27),
          primaryPose: HandPoseType.openPalm,
          primaryYaw: 0.82,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.53, 0.27),
          primaryPose: HandPoseType.openPalm,
          primaryYaw: 0.82,
        ),
      ],
    ),
    'nama': Sign3DChoreography(
      wordId: 'nama',
      handsRequired: 2,
      primaryPose: HandPoseType.twoFingers,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, true, true, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.58, 0.54),
          primaryPose: HandPoseType.twoFingers,
          primaryRoll: -0.55,
          secondaryOffset: Offset(0.42, 0.60),
          secondaryPose: HandPoseType.twoFingers,
          secondaryRoll: 0.55,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.52, 0.60),
          primaryPose: HandPoseType.twoFingers,
          primaryRoll: -0.65,
          secondaryOffset: Offset(0.46, 0.62),
          secondaryPose: HandPoseType.twoFingers,
          secondaryRoll: 0.65,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.56, 0.55),
          primaryPose: HandPoseType.twoFingers,
          primaryRoll: -0.55,
          secondaryOffset: Offset(0.44, 0.60),
          secondaryPose: HandPoseType.twoFingers,
          secondaryRoll: 0.55,
        ),
      ],
    ),
    'belajar': Sign3DChoreography(
      wordId: 'belajar',
      handsRequired: 2,
      primaryPose: HandPoseType.graspClose,
      anchorZone: SignAnchorZone.forehead,
      expectedExtendedFingers: [false, false, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.56, 0.64),
          primaryPose: HandPoseType.openPalm,
          primaryPitch: 0.65,
          secondaryOffset: Offset(0.40, 0.68),
          secondaryPose: HandPoseType.flatPalm,
          secondaryPitch: 1.0,
        ),
        HandKeyframe3D(
          progress: 0.65,
          primaryOffset: Offset(0.54, 0.30),
          primaryPose: HandPoseType.graspClose,
          primaryPitch: 0.25,
          secondaryOffset: Offset(0.40, 0.68),
          secondaryPose: HandPoseType.flatPalm,
          secondaryPitch: 1.0,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.54, 0.28),
          primaryPose: HandPoseType.graspClose,
          secondaryOffset: Offset(0.40, 0.68),
          secondaryPose: HandPoseType.flatPalm,
          secondaryPitch: 1.0,
        ),
      ],
    ),
    'apa': Sign3DChoreography(
      wordId: 'apa',
      handsRequired: 2,
      primaryPose: HandPoseType.openPalm,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.62, 0.60),
          primaryPose: HandPoseType.openPalm,
          primaryPitch: 0.85,
          primaryRoll: 0.25,
          secondaryOffset: Offset(0.38, 0.60),
          secondaryPose: HandPoseType.openPalm,
          secondaryPitch: 0.85,
          secondaryRoll: -0.25,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.66, 0.58),
          primaryPose: HandPoseType.openPalm,
          primaryPitch: 0.95,
          primaryRoll: 0.45,
          secondaryOffset: Offset(0.34, 0.58),
          secondaryPose: HandPoseType.openPalm,
          secondaryPitch: 0.95,
          secondaryRoll: -0.45,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.62, 0.60),
          primaryPose: HandPoseType.openPalm,
          primaryPitch: 0.85,
          primaryRoll: 0.25,
          secondaryOffset: Offset(0.38, 0.60),
          secondaryPose: HandPoseType.openPalm,
          secondaryPitch: 0.85,
          secondaryRoll: -0.25,
        ),
      ],
    ),
    'dimana': Sign3DChoreography(
      wordId: 'dimana',
      handsRequired: 1,
      primaryPose: HandPoseType.pointIndex,
      anchorZone: SignAnchorZone.neutralFront,
      expectedExtendedFingers: [false, true, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.56, 0.56),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: -0.28,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.64, 0.56),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: 0.28,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.56, 0.56),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: -0.28,
        ),
      ],
    ),
    'kapan': Sign3DChoreography(
      wordId: 'kapan',
      handsRequired: 2,
      primaryPose: HandPoseType.pointIndex,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, true, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.58, 0.56),
          primaryPose: HandPoseType.pointIndex,
          primaryYaw: 0.45,
          secondaryOffset: Offset(0.42, 0.62),
          secondaryPose: HandPoseType.pointIndex,
          secondaryRoll: 0.45,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.50, 0.52),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: -0.35,
          secondaryOffset: Offset(0.44, 0.62),
          secondaryPose: HandPoseType.pointIndex,
          secondaryRoll: 0.45,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.50, 0.60),
          primaryPose: HandPoseType.pointIndex,
          secondaryOffset: Offset(0.44, 0.62),
          secondaryPose: HandPoseType.pointIndex,
          secondaryRoll: 0.45,
        ),
      ],
    ),
    'siapa': Sign3DChoreography(
      wordId: 'siapa',
      handsRequired: 1,
      primaryPose: HandPoseType.pointIndex,
      anchorZone: SignAnchorZone.chin,
      expectedExtendedFingers: [false, true, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.54, 0.44),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: -0.2,
        ),
        HandKeyframe3D(
          progress: 0.5,
          primaryOffset: Offset(0.58, 0.39),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: 0.25,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.53, 0.44),
          primaryPose: HandPoseType.pointIndex,
          primaryRoll: -0.15,
        ),
      ],
    ),
    'cari': Sign3DChoreography(
      wordId: 'cari',
      handsRequired: 1,
      primaryPose: HandPoseType.cShape,
      anchorZone: SignAnchorZone.besideHead,
      expectedExtendedFingers: [true, true, true, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.54, 0.48),
          primaryPose: HandPoseType.cShape,
          primaryYaw: 0.45,
        ),
        HandKeyframe3D(
          progress: 0.35,
          primaryOffset: Offset(0.62, 0.40),
          primaryPose: HandPoseType.cShape,
          primaryYaw: 0.3,
        ),
        HandKeyframe3D(
          progress: 0.70,
          primaryOffset: Offset(0.58, 0.54),
          primaryPose: HandPoseType.cShape,
          primaryYaw: 0.45,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.54, 0.48),
          primaryPose: HandPoseType.cShape,
          primaryYaw: 0.45,
        ),
      ],
    ),
    'berangkat': Sign3DChoreography(
      wordId: 'berangkat',
      handsRequired: 1,
      primaryPose: HandPoseType.flatPalm,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [true, true, true, true, true],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.48, 0.64),
          primaryPose: HandPoseType.flatPalm,
          primaryPitch: 0.2,
        ),
        HandKeyframe3D(
          progress: 0.7,
          primaryOffset: Offset(0.66, 0.52),
          primaryPose: HandPoseType.flatPalm,
          primaryPitch: 0.85,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.68, 0.50),
          primaryPose: HandPoseType.flatPalm,
          primaryPitch: 0.90,
        ),
      ],
    ),
    'datang': Sign3DChoreography(
      wordId: 'datang',
      handsRequired: 1,
      primaryPose: HandPoseType.pointIndex,
      anchorZone: SignAnchorZone.chest,
      expectedExtendedFingers: [false, true, false, false, false],
      keyframes: [
        HandKeyframe3D(
          progress: 0.0,
          primaryOffset: Offset(0.70, 0.48),
          primaryPose: HandPoseType.pointIndex,
          primaryPitch: 0.45,
          primaryRoll: 0.25,
        ),
        HandKeyframe3D(
          progress: 0.7,
          primaryOffset: Offset(0.52, 0.60),
          primaryPose: HandPoseType.hookIndex,
          primaryPitch: -0.25,
          primaryRoll: -0.15,
        ),
        HandKeyframe3D(
          progress: 1.0,
          primaryOffset: Offset(0.50, 0.62),
          primaryPose: HandPoseType.hookIndex,
          primaryPitch: -0.30,
        ),
      ],
    ),
  };
}
