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

  ({List<int> patternMs, List<int> amplitudes}) _buildBurstProfile(
    SoundAlertCategory category,
    bool pocketBoost,
  ) {
    return switch (category) {
      SoundAlertCategory.sirenAlarm => pocketBoost
          ? (
              patternMs: const [0, 420, 90, 420, 90, 460],
              amplitudes: const [0, 255, 0, 255, 0, 255],
            )
          : (
              patternMs: const [0, 180, 90, 180, 90, 220],
              amplitudes: const [0, 220, 0, 220, 0, 240],
            ),
      SoundAlertCategory.vehicleHorn => pocketBoost
          ? (
              patternMs: const [0, 480, 110, 380],
              amplitudes: const [0, 255, 0, 255],
            )
          : (
              patternMs: const [0, 260, 100, 180],
              amplitudes: const [0, 230, 0, 210],
            ),
      SoundAlertCategory.doorbellKnock => pocketBoost
          ? (
              patternMs: const [0, 360, 100, 360],
              amplitudes: const [0, 255, 0, 240],
            )
          : (
              patternMs: const [0, 140, 110, 140],
              amplitudes: const [0, 190, 0, 190],
            ),
      _ => pocketBoost
          ? (
              patternMs: const [0, 360, 120, 360],
              amplitudes: const [0, 235, 0, 235],
            )
          : (
              patternMs: const [0, 140, 120, 140],
              amplitudes: const [0, 175, 0, 175],
            ),
    };
  }

  @override
  Future<void> sendAlert(
    FeelSoundEvent event, {
    bool pocketBoostEnabled = false,
  }) async {
    if (!_connected) return;
    final burst = _buildBurstProfile(event.category, pocketBoostEnabled);
    try {
      await _channel.invokeMethod('sendAlert', <String, dynamic>{
        'category': event.category.name,
        'title': event.title,
        'hapticSignatureName': event.hapticSignatureName,
        'confidence': event.confidence,
        'pocketBoostEnabled': pocketBoostEnabled,
        'patternMs': burst.patternMs,
        'amplitudes': burst.amplitudes,
        'timestampMs': event.timestamp.millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('Wearable relay disconnected during sendAlert: $e');
      _connected = false;
    }
  }
}
