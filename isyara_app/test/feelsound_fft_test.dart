import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:isyara_app/models/feelsound_models.dart';
import 'package:isyara_app/services/feelsound_service.dart';

void main() {
  group('FeelSoundFftAnalyzer — Sub-Bass 20-250 Hz & YAMNet Mapping', () {
    test('Isolates 80 Hz sub-bass energy above 2000 Hz vocal tone', () {
      const sr = 16000;
      const n = 1024;

      final bassWave = List<double>.generate(
        n,
        (i) => 0.8 * math.sin(2 * math.pi * 80.0 * i / sr),
      );
      final highWave = List<double>.generate(
        n,
        (i) => 0.8 * math.sin(2 * math.pi * 2000.0 * i / sr),
      );

      final bassRes = FeelSoundFftAnalyzer.analyze(bassWave);
      final highRes = FeelSoundFftAnalyzer.analyze(highWave);

      expect(bassRes.subBassEnergy, greaterThan(0.20));
      expect(highRes.subBassEnergy, lessThan(0.05));
      expect(bassRes.subBassEnergy, greaterThan(highRes.subBassEnergy * 4));
      expect(bassRes.bandEnergies.length, 7);
    });

    test('Maps YAMNet AudioSet labels to semantic SoundAlertCategory', () {
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Police car (siren)'),
        SoundAlertCategory.sirenAlarm,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Vehicle horn, car horn, honking'),
        SoundAlertCategory.vehicleHorn,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Doorbell'),
        SoundAlertCategory.doorbellKnock,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Music'),
        SoundAlertCategory.music,
      );
    });
  });
}
