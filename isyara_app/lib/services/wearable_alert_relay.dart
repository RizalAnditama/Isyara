import '../models/feelsound_models.dart';

/// Phase 2 wearable wrist-alert relay contract (BLE / Wear OS companion).
/// Kept as an offline no-op stub in Phase 1 per architectural scope.
abstract class WearableAlertRelay {
  bool get isConnected;
  Future<void> sendAlert(FeelSoundEvent event);
}

class Phase2WearableRelayStub implements WearableAlertRelay {
  const Phase2WearableRelayStub();

  @override
  bool get isConnected => false;

  @override
  Future<void> sendAlert(FeelSoundEvent event) async {
    // Phase 2 BLE / Wear OS smartwatch companion relay hook.
  }
}
