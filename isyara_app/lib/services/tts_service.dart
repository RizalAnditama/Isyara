import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Offline-aware multi-AppLocale Text-to-Speech service.
/// Verifies `isLanguageInstalled` and applies explicit BCP-47 fallback chains
/// (`en-SG -> en-GB -> en-US`, `fil-PH -> tl-PH`), degrading silently to
/// visual-only mode when an offline voice pack is unavailable (e.g. `my-MM`).
class TtsService {
  static const Map<String, List<String>> _localeFallbacks = {
    'id-ID': ['id-ID'],
    'en-US': ['en-US', 'en-GB'],
    'en-SG': ['en-SG', 'en-GB', 'en-US'],
    'ms-MY': ['ms-MY', 'id-ID'],
    'fil-PH': ['fil-PH', 'tl-PH'],
    'th-TH': ['th-TH'],
    'vi-VN': ['vi-VN'],
    'km-KH': ['km-KH'],
    'my-MM': ['my-MM'],
  };

  FlutterTts? _tts;
  bool _initialized = false;
  String _requestedLocale = 'id-ID';
  String? _activeVoiceLocale;
  bool _offlineVoiceAvailable = true;

  String get requestedLocale => _requestedLocale;
  String? get activeVoiceLocale => _activeVoiceLocale;
  bool get isOfflineVoiceAvailable => _offlineVoiceAvailable;

  Future<void> init({String appLocaleCode = 'id-ID'}) async {
    if (!_initialized) {
      try {
        _tts = FlutterTts();
        await _tts!.setSpeechRate(0.48);
        await _tts!.setPitch(1.0);
        _initialized = true;
      } catch (e) {
        debugPrint('TtsService init skipped: $e');
        return;
      }
    }
    await setAppLocale(appLocaleCode);
  }

  Future<bool> setAppLocale(String appLocaleCode) async {
    _requestedLocale = appLocaleCode;
    final tts = _tts;
    if (tts == null) return false;

    final candidates = _localeFallbacks[appLocaleCode] ?? [appLocaleCode];
    for (final candidate in candidates) {
      try {
        final installed = await tts.isLanguageInstalled(candidate);
        if (installed == true) {
          final res = await tts.setLanguage(candidate);
          if (res == 1 || res == true || res == null) {
            _activeVoiceLocale = candidate;
            _offlineVoiceAvailable = true;
            return true;
          }
        }
      } catch (_) {}
    }

    // Visual-only safe fallback: do not speak in the wrong language
    _activeVoiceLocale = null;
    _offlineVoiceAvailable = false;
    return false;
  }

  Future<void> speak(
    String text, {
    bool urgent = false,
    String? appLocaleCode,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await init(appLocaleCode: appLocaleCode ?? _requestedLocale);
    if (appLocaleCode != null && appLocaleCode != _requestedLocale) {
      await setAppLocale(appLocaleCode);
    }
    if (!_offlineVoiceAvailable || _activeVoiceLocale == null) {
      return;
    }
    try {
      await _tts?.setVolume(urgent ? 1.0 : 0.9);
      await _tts?.stop();
      await _tts?.speak(trimmed);
    } catch (e) {
      debugPrint('TtsService speak skipped: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }
}
