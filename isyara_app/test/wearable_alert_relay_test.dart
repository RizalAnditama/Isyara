import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:isyara_app/models/feelsound_models.dart';
import 'package:isyara_app/services/feelsound_service.dart';
import 'package:isyara_app/services/wearable_alert_relay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('isyara/wearable');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('AndroidWearableAlertRelay & Zero-Raw-Data Seam (#16)', () {
    test('connects, sends Pocket Boost semantic payload without raw PCM, and survives disconnect',
        () async {
      final capturedCalls = <MethodCall>[];
      var shouldThrowOnSend = false;
      var deliveredResponse = true;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        capturedCalls.add(call);
        switch (call.method) {
          case 'connect':
            return {'connected': true, 'deviceName': 'Galaxy Watch'};
          case 'sendAlert':
            if (shouldThrowOnSend) {
              throw PlatformException(code: 'DISCONNECTED');
            }
            return {'delivered': deliveredResponse};
          case 'disconnect':
            return true;
          default:
            return null;
        }
      });

      final relay = AndroidWearableAlertRelay();
      expect(relay.isConnected, isFalse);

      final ok = await relay.connect();
      expect(ok, isTrue);
      expect(relay.isConnected, isTrue);
      expect(relay.connectedDeviceName, 'Galaxy Watch');

      final sirenEvent = FeelSoundEvent(
        category: SoundAlertCategory.sirenAlarm,
        title: 'Sirine & Alarm Terdeteksi',
        rawLabel: 'Siren',
        confidence: 0.92,
        timestamp: DateTime(2026, 12, 26, 12, 0),
        shouldFlashScreen: true,
        hapticSignatureName: 'Sirine Darurat',
      );

      await relay.sendAlert(sirenEvent, pocketBoostEnabled: true);
      final sendCall =
          capturedCalls.where((c) => c.method == 'sendAlert').single;
      final args = Map<String, dynamic>.from(sendCall.arguments as Map);
      expect(args['category'], 'sirenAlarm');
      expect(args['pocketBoostEnabled'], isTrue);
      expect(args['patternMs'], isA<List<dynamic>>());
      expect((args['patternMs'] as List).length, greaterThanOrEqualTo(4));
      expect(args.containsKey('pcm'), isFalse);
      expect(args.containsKey('audio_pcm'), isFalse);
      expect(args.containsKey('rawAudio'), isFalse);

      // Disconnection via delivered:false clears isConnected without throwing
      deliveredResponse = false;
      await relay.sendAlert(sirenEvent, pocketBoostEnabled: false);
      expect(relay.isConnected, isFalse);

      // Reconnect then throw inside native bridge -> recovers without throwing
      await relay.connect();
      expect(relay.isConnected, isTrue);
      shouldThrowOnSend = true;
      await relay.sendAlert(sirenEvent, pocketBoostEnabled: false);
      expect(relay.isConnected, isFalse);
    });

    test('FeelSoundService relays alerts when attached without blocking phone flow',
        () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'connect') {
          return {'connected': true, 'deviceName': 'WearOS Companion'};
        }
        return {'delivered': true};
      });

      final relay = AndroidWearableAlertRelay();
      await relay.connect();
      final feelSound = FeelSoundService()
        ..attachWearableRelay(relay)
        ..setPocketBoostEnabled(true);

      // Silence -> loud impulse on chunk index divisible by 4 triggers test alert/relay path
      final silence = List<double>.filled(1024, 0.001);
      await feelSound.processTestPcmChunk(silence, nowMsOverride: 1000);
      await feelSound.processTestPcmChunk(silence, nowMsOverride: 1050);
      await feelSound.processTestPcmChunk(silence, nowMsOverride: 1100);
      await feelSound.processTestPcmChunk(
        List<double>.filled(1024, 0.8),
        nowMsOverride: 1200,
      );

      expect(calls, contains('connect'));
      expect(feelSound.isPocketBoostEnabled, isTrue);
    });
  });
}
