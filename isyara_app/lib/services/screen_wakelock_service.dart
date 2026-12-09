import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

/// Reference-counted screen keep-awake helper for active camera sessions.
/// Defaults to keeping the screen bright for 30 minutes so Samsung/Android
/// power-saving 15s timeouts don't interrupt BISINDO signing practice.
class ScreenWakelockService {
  static const MethodChannel _channel = MethodChannel('isyara/screen');
  static const Duration defaultTimeout = Duration(minutes: 30);

  static int _activeHolders = 0;

  @visibleForTesting
  static int get activeHolders => _activeHolders;

  static Future<void> acquireCameraWakelock({
    Duration timeout = defaultTimeout,
  }) async {
    _activeHolders++;
    try {
      await _channel.invokeMethod('keepScreenOn', {
        'timeoutMs': timeout.inMilliseconds,
      });
    } catch (_) {}
  }

  static Future<void> releaseCameraWakelock() async {
    if (_activeHolders > 0) {
      _activeHolders--;
    }
    if (_activeHolders > 0) return;
    try {
      await _channel.invokeMethod('releaseScreenOn');
    } catch (_) {}
  }
}
