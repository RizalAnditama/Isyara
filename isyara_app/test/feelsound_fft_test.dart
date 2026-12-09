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
        FeelSoundService.mapYamnetLabelToCategory('"Alarm clock"'),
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
        FeelSoundService.mapYamnetLabelToCategory('Knock'),
        SoundAlertCategory.doorbellKnock,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Clapping'),
        SoundAlertCategory.doorbellKnock,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Shout'),
        SoundAlertCategory.voiceCall,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Music'),
        SoundAlertCategory.music,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Belly laugh'),
        SoundAlertCategory.ambientSafe,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Wedding music'),
        SoundAlertCategory.ambientSafe,
      );
      expect(
        FeelSoundService.mapYamnetLabelToCategory('Engine knocking'),
        SoundAlertCategory.ambientSafe,
      );
    });

    test('Silence triggers zero tactile feedback while real acoustic peaks trigger Radar and Tactile with motor blankout',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final service = FeelSoundService();
      await service.setRadarActive(true);
      await service.setAmbientTactileActive(true);
      service.setHapticEnabled(true);

      final events = <FeelSoundEvent>[];
      final sub = service.eventStream.listen(events.add);

      // 1. Steady quiet room noise (~0.015 RMS) must NOT trigger fake dummy buzzes
      final quiet = List<double>.generate(
        1024,
        (i) => 0.015 * math.sin(2 * math.pi * 120.0 * i / 16000),
      );
      for (var k = 0; k < 5; k++) {
        await service.processTestPcmChunk(quiet, nowMsOverride: 1000 + k * 70);
      }
      expect(service.lastTactilePulse, isNull);
      expect(events, isEmpty);

      // 2. Sharp knock/clap impulse (~500 Hz loud burst) triggers doorbellKnock & proportional haptic
      final knock = List<double>.generate(
        1024,
        (i) => 0.72 * math.sin(2 * math.pi * 520.0 * i / 16000),
      );
      await service.processTestPcmChunk(knock, nowMsOverride: 1500);
      await Future<void>.delayed(Duration.zero);

      final pulse = service.lastTactilePulse;
      expect(pulse, isNotNull);
      expect(pulse!.excess, greaterThan(0.35));
      expect(events.map((e) => e.category), contains(SoundAlertCategory.doorbellKnock));

      // 3. Immediate rumble during motor blankout window is ignored (no feedback loop)
      final rumble = List<double>.generate(
        1024,
        (i) => 0.80 * math.sin(2 * math.pi * 140.0 * i / 16000),
      );
      await service.processTestPcmChunk(rumble, nowMsOverride: 1540);
      expect(service.lastTactilePulse, equals(pulse));

      await sub.cancel();
      await service.dispose();
    });
  });
}
