import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SpeechTranscriptEvent {
  final String text;
  final bool isFinal;
  final bool? isListeningStatus;
  final String? errorMessage;

  const SpeechTranscriptEvent({
    this.text = '',
    this.isFinal = false,
    this.isListeningStatus,
    this.errorMessage,
  });
}

/// Native Android Indonesian Speech-to-Text service (`isyara/speech` & `isyara/speech_events`).
/// Processes audio in RAM without writing recordings to disk.
class SpeechToTextService {
  static const MethodChannel _channel = MethodChannel('isyara/speech');
  static const EventChannel _eventsChannel = EventChannel('isyara/speech_events');

  StreamSubscription<dynamic>? _sub;
  final StreamController<SpeechTranscriptEvent> _controller =
      StreamController<SpeechTranscriptEvent>.broadcast();

  bool _isListening = false;
  String? _lastError;

  Stream<SpeechTranscriptEvent> get transcriptStream => _controller.stream;
  bool get isListening => _isListening;
  String? get lastError => _lastError;

  Future<bool> isAvailable() async {
    try {
      final avail = await _channel.invokeMethod<bool>('isAvailable');
      return avail == true;
    } catch (_) {
      return false;
    }
  }

  void _ensureSubscribed() {
    if (_sub != null) return;
    try {
      _sub = _eventsChannel.receiveBroadcastStream().listen(
        (dynamic raw) {
          if (raw is! Map) return;
          final map = Map<dynamic, dynamic>.from(raw);
          final type = map['type']?.toString() ?? '';
          switch (type) {
            case 'status':
              final active = map['listening'] == true;
              _isListening = active;
              if (!_controller.isClosed) {
                _controller.add(SpeechTranscriptEvent(isListeningStatus: active));
              }
            case 'partial':
              final txt = map['text']?.toString() ?? '';
              _lastError = null;
              if (txt.isNotEmpty && !_controller.isClosed) {
                _controller.add(SpeechTranscriptEvent(text: txt, isFinal: false));
              }
            case 'final':
              final txt = map['text']?.toString() ?? '';
              _lastError = null;
              if (txt.isNotEmpty && !_controller.isClosed) {
                _controller.add(SpeechTranscriptEvent(text: txt, isFinal: true));
              }
            case 'error':
              final msg = map['message']?.toString() ?? 'Speech-to-Text bermasalah';
              _lastError = msg;
              _isListening = false;
              if (!_controller.isClosed) {
                _controller.add(
                  SpeechTranscriptEvent(
                    isListeningStatus: false,
                    errorMessage: msg,
                  ),
                );
              }
          }
        },
        onError: (Object err) {
          _lastError = err.toString();
          _isListening = false;
          if (!_controller.isClosed) {
            _controller.add(
              SpeechTranscriptEvent(
                isListeningStatus: false,
                errorMessage: _lastError,
              ),
            );
          }
        },
      );
    } catch (e) {
      debugPrint('Speech event channel skipped: $e');
    }
  }

  Future<bool> startListening({
    String locale = 'id-ID',
    bool continuous = true,
  }) async {
    _ensureSubscribed();
    _lastError = null;
    try {
      final started = await _channel.invokeMethod<bool>('startListening', {
        'locale': locale,
        'continuous': continuous,
      });
      _isListening = started == true;
      if (!_controller.isClosed) {
        _controller.add(SpeechTranscriptEvent(isListeningStatus: _isListening));
      }
      return _isListening;
    } catch (e) {
      _lastError = 'Speech-to-Text tidak tersedia di perangkat ini';
      _isListening = false;
      if (!_controller.isClosed) {
        _controller.add(
          SpeechTranscriptEvent(
            isListeningStatus: false,
            errorMessage: _lastError,
          ),
        );
      }
      return false;
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    try {
      await _channel.invokeMethod('stopListening');
    } catch (_) {}
    if (!_controller.isClosed) {
      _controller.add(const SpeechTranscriptEvent(isListeningStatus: false));
    }
  }

  Future<void> dispose() async {
    await stopListening();
    await _sub?.cancel();
    _sub = null;
    await _controller.close();
  }
}
