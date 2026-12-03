import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  FlutterTts? _tts;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    try {
      _tts = FlutterTts();
      await _tts!.setLanguage('id-ID');
      await _tts!.setSpeechRate(0.48);
      await _tts!.setPitch(1.0);
      _initialized = true;
    } catch (e) {
      debugPrint('TtsService init skipped: $e');
    }
  }

  Future<void> speak(String text, {bool urgent = false}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await init();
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
