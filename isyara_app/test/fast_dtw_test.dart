import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:isyara_app/models/recognition_models.dart';
import 'package:isyara_app/services/fast_dtw_engine.dart';

List<List<double>> _makeWaveSequence({
  required int length,
  required double freq,
  required double amp,
}) {
  return List.generate(length, (t) {
    final u = t / math.max(1, length - 1);
    final frame = List<double>.filled(126, 0.0);
    for (var lm = 1; lm < 21; lm++) {
      frame[lm * 3] = math.sin(u * math.pi * freq) * amp + lm * 0.03;
      frame[lm * 3 + 1] = math.cos(u * math.pi * freq) * amp;
    }
    return frame;
  });
}

void main() {
  const dtw = FastDtwEngine();

  group('FastDtwEngine — Few-Shot Kamus Dialek Pribadi', () {
    test('Wrist-centered & middle-MCP scaling normalization is translation invariant', () {
      final rawA = List<double>.filled(126, 0.0);
      final rawB = List<double>.filled(126, 0.0);

      // Hand 1 wrist at (0.2, 0.3), middle MCP (lm 9) at (0.2, 0.2) -> scale 0.1
      rawA[0] = 0.2;
      rawA[1] = 0.3;
      rawA[27] = 0.2;
      rawA[28] = 0.2;
      rawA[12] = 0.25; // index tip
      rawA[13] = 0.15;

      // Same hand shifted and scaled 2x
      rawB[0] = 0.6;
      rawB[1] = 0.7;
      rawB[27] = 0.6;
      rawB[28] = 0.5;
      rawB[12] = 0.7;
      rawB[13] = 0.4;

      final normA = FastDtwEngine.normalizeHandVector126(rawA);
      final normB = FastDtwEngine.normalizeHandVector126(rawB);

      expect(normA[12], closeTo(normB[12], 1e-4));
      expect(normA[13], closeTo(normB[13], 1e-4));
    });

    test('Matches time-warped dialect sequence over dissimilar gesture', () {
      final kantinSample = _makeWaveSequence(length: 25, freq: 1.0, amp: 0.4);
      final kantinQueryWarped = _makeWaveSequence(length: 34, freq: 1.0, amp: 0.4);
      final otherSample = _makeWaveSequence(length: 25, freq: 3.5, amp: -0.7);

      final entries = [
        CustomDialectEntry(
          id: 1,
          word: 'Kantin Teknik',
          samples: [kantinSample],
          createdAt: DateTime(2026, 12, 3),
        ),
        CustomDialectEntry(
          id: 2,
          word: 'Perpus Pusat',
          samples: [otherSample],
          createdAt: DateTime(2026, 12, 3),
        ),
      ];

      final match = dtw.matchBest(kantinQueryWarped, entries);
      expect(match, isNotNull);
      expect(match!.entry.word, 'Kantin Teknik');
      expect(match.confidence, greaterThanOrEqualTo(0.70));
    });
  });
}
