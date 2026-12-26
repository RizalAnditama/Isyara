import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/feelsound_models.dart';

/// Contract for relaying semantic FeelSound alerts to a paired wrist wearable
/// (Wear OS Data Layer / BLE companion) without storing or transmitting raw PCM audio.
abstract class WearableAlertRelay {
  bool get isConnected;
  String? get connectedDeviceName;
  Future<bool> connect();
  Future<void> disconnect();
  Future<void> sendAlert(
    FeelSoundEvent event, {
    bool pocketBoostEnabled = false,
  });
}

class Phase2WearableRelayStub implements WearableAlertRelay {
  const Phase2WearableRelayStub();

  @override
  bool get isConnected => false;

  @override
  String? get connectedDeviceName => null;

  @override
  Future<bool> connect() async => false;

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> sendAlert(
    FeelSoundEvent event, {
    bool pocketBoostEnabled = false,
  }) async {}
}

/// Native Android bridge (`MethodChannel('isyara/wearable')`) forwarding semantic
/// `FeelSoundEvent` notifications and Pocket Boost vibration patterns to paired watches.
class AndroidWearableAlertRelay implements WearableAlertRelay {
  static const MethodChannel _channel = MethodChannel('isyara/wearable');

  bool _connected = false;
  String? _deviceName;

  @override
  bool get isConnected => _connected;

  @override
  String? get connectedDeviceName => _deviceName;

  @override
  Future<bool> connect() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('connect');
      _connected = res?['connected'] == true;
      _deviceName = res?['deviceName']?.toString();
      return _connected;
    } catch (e) {
      debugPrint('Wearable connect skipped: $e');
      _connected = false;
      _deviceName = null;
      return false;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod<bool>('disconnect');
    } catch (_) {}
    _connected = false;
    _deviceName = null;
  }

  static List<int> burstPatternFor(
    SoundAlertCategory category, {
    required bool pocketBoost,
  }) {
    return switch (category) {
      SoundAlertCategory.sirenAlarm => pocketBoost
          ? const [0, 480, 110, 480, 110, 480]
          : const [0, 240, 90, 240, 90, 240],
      SoundAlertCategory.vehicleHorn => pocketBoost
          ? const [0, 380, 90, 380]
          : const [0, 120, 80, 120],
      SoundAlertCategory.doorbellKnock => pocketBoost
          ? const [0, 350, 90, 180]
          : const [0, 65, 65, 65, 65, 65],
      _ => pocketBoost ? const [0, 360] : const [0, 140],
    };
  }

  @override
  Future<void> sendAlert(
    FeelSoundEvent event, {
    bool pocketBoostEnabled = false,
  }) async {
    if (!_connected) return;
    final patternMs = burstPatternFor(
      event.category,
      pocketBoost: pocketBoostEnabled,
    );
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'sendAlert',
        <String, dynamic>{
          'category': event.category.name,
          'title': event.title,
          'pocketBoostEnabled': pocketBoostEnabled,
          'patternMs': patternMs,
          'timestampMs': event.timestamp.millisecondsSinceEpoch,
        },
      );
      if (res?['delivered'] != true) {
        _connected = false;
      }
    } catch (e) {
      debugPrint('Wearable relay disconnected during sendAlert: $e');
      _connected = false;
    }
  }
}
