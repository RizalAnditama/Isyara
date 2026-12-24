import 'dart:math' as math;

import '../models/recognition_models.dart';

class FastDtwMatch {
  final CustomDialectEntry entry;
  final double distance;
  final double confidence;

  const FastDtwMatch({
    required this.entry,
    required this.distance,
    required this.confidence,
  });
}

/// On-device Few-Shot FastDTW engine for Kamus Dialek Pribadi & ASEAN Sign Packs.
/// Normalizes 144-dim frames (126-dim hands + 18-dim shoulder-normalized upper pose)
/// with graceful 126-dim fallback for legacy entries, then performs banded Sakoe-Chiba DTW.
class FastDtwEngine {
  final int sakoeChibaRadius;
  final double poseWeight;

  const FastDtwEngine({
    this.sakoeChibaRadius = 5,
    this.poseWeight = 0.65,
  });

  /// Normalizes a raw 126-dim hand frame (2 hands x 21 landmarks x 3)
  /// relative to each hand's wrist (landmark 0) and palm scale (wrist -> middle MCP).
  static List<double> normalizeHandVector126(List<double> raw) {
    final out = List<double>.filled(126, 0.0);
    if (raw.length < 126) return out;

    for (var hand = 0; hand < 2; hand++) {
      final base = hand * 63;
      final wx = raw[base];
      final wy = raw[base + 1];
      final wz = raw[base + 2];

      var energy = 0.0;
      for (var i = 0; i < 63; i++) {
        energy += raw[base + i].abs();
      }
      if (energy < 1e-5) continue;

      final mx = raw[base + 27] - wx;
      final my = raw[base + 28] - wy;
      final mz = raw[base + 29] - wz;
      var scale = math.sqrt(mx * mx + my * my + mz * mz);
      if (scale < 1e-4) scale = 1.0;

      for (var lm = 0; lm < 21; lm++) {
        final idx = base + lm * 3;
        out[idx] = (raw[idx] - wx) / scale;
        out[idx + 1] = (raw[idx + 1] - wy) / scale;
        out[idx + 2] = (raw[idx + 2] - wz) / scale;
      }
    }
    return out;
  }

  /// Normalizes a 144-dim frame (126-dim hands + 18-dim upper pose).
  /// Assumes dims 126..143 are already shoulder-centered & scaled from native bridge.
  static List<double> normalizeFeatureVector144(List<double> raw) {
    final out = List<double>.filled(144, 0.0);
    if (raw.length >= 126) {
      final hands = normalizeHandVector126(raw.sublist(0, 126));
      for (var i = 0; i < 126; i++) {
        out[i] = hands[i];
      }
    }
    if (raw.length >= 144) {
      for (var i = 126; i < 144; i++) {
        out[i] = raw[i];
      }
    }
    return out;
  }

  /// Computes average wrist/feature velocity across sequence to gate idle frames.
  static double meanMotionEnergy(List<List<double>> sequence) {
    if (sequence.length < 2) return 0.0;
    var total = 0.0;
    for (var t = 1; t < sequence.length; t++) {
      final a = sequence[t - 1];
      final b = sequence[t];
      final len = math.min(126, math.min(a.length, b.length));
      var diff = 0.0;
      for (var i = 0; i < len; i++) {
        final d = b[i] - a[i];
        diff += d * d;
      }
      total += math.sqrt(diff / math.max(1, len));
    }
    return total / (sequence.length - 1);
  }

  /// Computes normalized Sakoe-Chiba banded DTW distance per frame between two sequences.
  double computeDistance(
    List<List<double>> seqA,
    List<List<double>> seqB,
  ) {
    if (seqA.isEmpty || seqB.isEmpty) return double.infinity;

    final n = seqA.length;
    final m = seqB.length;
    final radius = math.max(sakoeChibaRadius, (n - m).abs() + 2);

    var prev = List<double>.filled(m + 1, double.infinity);
    var curr = List<double>.filled(m + 1, double.infinity);
    prev[0] = 0.0;

    for (var i = 1; i <= n; i++) {
      curr.fillRange(0, m + 1, double.infinity);
      final jStart = math.max(1, i - radius);
      final jEnd = math.min(m, i + radius);

      for (var j = jStart; j <= jEnd; j++) {
        final cost = _frameDistance(seqA[i - 1], seqB[j - 1]);
        final bestPrev = math.min(
          prev[j],
          math.min(curr[j - 1], prev[j - 1]),
        );
        curr[j] = cost + bestPrev;
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }

    return prev[m] / (n + m);
  }

  double _frameDistance(List<double> a, List<double> b) {
    final len = math.min(a.length, b.length);
    if (len == 0) return double.infinity;
    final handLen = math.min(126, len);
    var handSumSq = 0.0;
    for (var i = 0; i < handLen; i++) {
      final d = a[i] - b[i];
      handSumSq += d * d;
    }
    final handDist = math.sqrt(handSumSq / handLen);

    // Only compare upper-pose dims 126..143 when BOTH sequences carry 144 dims
    // and at least one frame has non-zero pose data (graceful 126-dim fallback).
    if (len >= 144) {
      var poseEnergy = 0.0;
      var poseSumSq = 0.0;
      for (var i = 126; i < 144; i++) {
        poseEnergy += a[i].abs() + b[i].abs();
        final d = a[i] - b[i];
        poseSumSq += d * d;
      }
      if (poseEnergy > 1e-4) {
        final poseDist = math.sqrt(poseSumSq / 18.0);
        return (handDist + poseWeight * poseDist) / (1.0 + poseWeight);
      }
    }
    return handDist;
  }

  /// Finds the closest matching custom dialect or Sign Pack template above threshold.
  FastDtwMatch? matchBest(
    List<List<double>> querySequence,
    List<CustomDialectEntry> entries, {
    String? activeSignSystemId,
    double maxDistanceThreshold = 0.55,
  }) {
    if (querySequence.isEmpty || entries.isEmpty) return null;

    CustomDialectEntry? bestEntry;
    var bestDistance = double.infinity;

    for (final entry in entries) {
      if (activeSignSystemId != null &&
          entry.signSystemId.isNotEmpty &&
          entry.signSystemId != activeSignSystemId) {
        continue;
      }
      for (final sample in entry.samples) {
        if (sample.isEmpty) continue;
        final d = computeDistance(querySequence, sample);
        if (d < bestDistance) {
          bestDistance = d;
          bestEntry = entry;
        }
      }
    }

    if (bestEntry == null || bestDistance > maxDistanceThreshold) {
      return null;
    }

    final conf = (1.0 - (bestDistance / maxDistanceThreshold) * 0.45)
        .clamp(0.55, 0.99);
    return FastDtwMatch(
      entry: bestEntry,
      distance: bestDistance,
      confidence: conf,
    );
  }
}
