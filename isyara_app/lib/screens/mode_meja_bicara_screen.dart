import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/speech_to_text_service.dart';
import '../services/tts_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';
import '../widgets/isyara_virtual_keyboard.dart';

class ModeMejaBicaraScreen extends StatefulWidget {
  const ModeMejaBicaraScreen({super.key});

  @override
  State<ModeMejaBicaraScreen> createState() => _ModeMejaBicaraScreenState();
}

class _ModeMejaBicaraScreenState extends State<ModeMejaBicaraScreen> {
  String _activeLocaleCode(BuildContext context) {
    try {
      return context.read<AppState>().settings.appLocaleCode;
    } catch (_) {
      return 'id-ID';
    }
  }

  List<({String label, String message})> _listenerQuickChips(
    AppLocalizations? l10n,
  ) =>
      [
        (
          label: l10n?.talkQuickWaitLabel ?? 'Sebentar',
          message: l10n?.talkQuickWaitMsg ?? 'Mohon tunggu sebentar, ya.',
        ),
        (
          label: l10n?.talkQuickSitLabel ?? 'Silakan Duduk',
          message:
              l10n?.talkQuickSitMsg ?? 'Silakan duduk terlebih dahulu.',
        ),
      ];

  List<({String label, String message, bool primary})> _deafQuickChips(
    AppLocalizations? l10n,
  ) =>
      [
        (
          label: l10n?.talkQuickSlowLabel ?? 'Pelan',
          message: l10n?.talkQuickSlowMsg ?? 'Mohon bicara lebih pelan.',
          primary: true,
        ),
        (
          label: l10n?.talkQuickRepeatLabel ?? 'Ulangi',
          message: l10n?.talkQuickRepeatMsg ?? 'Mohon ulangi sekali lagi.',
          primary: false,
        ),
      ];

  late TtsService _tts;
  final SpeechToTextService _stt = SpeechToTextService();
  final TextEditingController _deafInputController = TextEditingController();
  final TextEditingController _listenerInputController = TextEditingController();
  final FocusNode _deafFocusNode = FocusNode();
  final FocusNode _listenerFocusNode = FocusNode();
  final ScrollController _listenerScrollController = ScrollController();

  StreamSubscription<SpeechTranscriptEvent>? _sttSub;

  String _deafMessage = 'Saya mau ambil antrian poli.';
  String _listenerCaption = 'Silakan tunggu nomor 14, ya.';
  String _partialSpeech = '';
  bool _sessionWiped = false;
  bool _speakDeafMessages = true;
  bool _sttListening = false;
  bool _showListenerKeyboard = false;
  String? _sttError;
  bool _sttOfflinePackMissing = false;
  bool _voiceOfflineUnavailable = false;

  @override
  void initState() {
    super.initState();
    _deafFocusNode.addListener(_handleDeafFocusChange);
    try {
      _tts = context.read<TtsService>();
    } catch (_) {
      _tts = TtsService();
    }

    _sttSub = _stt.transcriptStream.listen((ev) {
      if (!mounted) return;
      setState(() {
        if (ev.isListeningStatus != null) {
          _sttListening = ev.isListeningStatus!;
          if (!_sttListening) _partialSpeech = '';
        }
        if (ev.errorMessage != null) {
          _sttError = ev.errorMessage;
          _sttOfflinePackMissing = ev.isOfflinePackUnavailable;
        } else if (ev.text.isNotEmpty) {
          _sttError = null;
          _sttOfflinePackMissing = false;
          _sessionWiped = false;
          if (ev.isFinal) {
            _listenerCaption = ev.text;
            _partialSpeech = '';
          } else {
            _partialSpeech = ev.text;
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _sttSub?.cancel();
    _stt.dispose();
    _deafFocusNode.removeListener(_handleDeafFocusChange);
    _deafFocusNode.dispose();
    _listenerFocusNode.dispose();
    _listenerScrollController.dispose();
    _deafInputController.dispose();
    _listenerInputController.dispose();
    super.dispose();
  }

  void _handleDeafFocusChange() {
    if (_deafFocusNode.hasFocus && _showListenerKeyboard && mounted) {
      _closeListenerKeyboard();
    }
  }

  void _openListenerKeyboard() {
    _deafFocusNode.unfocus();
    SystemChannels.textInput
        .invokeMethod<void>('TextInput.hide')
        .catchError((_) {});
    _listenerFocusNode.requestFocus();
    if (!_showListenerKeyboard) {
      setState(() => _showListenerKeyboard = true);
    }
  }

  void _closeListenerKeyboard() {
    _listenerFocusNode.unfocus();
    if (_listenerScrollController.hasClients &&
        _listenerScrollController.offset != 0) {
      _listenerScrollController.jumpTo(0);
    }
    if (_showListenerKeyboard && mounted) {
      setState(() => _showListenerKeyboard = false);
    }
  }

  Future<void> _sendDeafMessage(String text, {bool clearInput = false}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _deafMessage = trimmed;
      _sessionWiped = false;
      if (clearInput) _deafInputController.clear();
    });
    if (_speakDeafMessages) {
      final localeCode = _activeLocaleCode(context);
      await _tts.speak(trimmed, appLocaleCode: localeCode);
      if (mounted) {
        setState(() {
          _voiceOfflineUnavailable = !_tts.isOfflineVoiceAvailable;
        });
      }
    }
  }

  void _sendListenerMessage(String text, {bool clearInput = false}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    HapticFeedback.lightImpact();
    _listenerFocusNode.unfocus();
    if (_listenerScrollController.hasClients &&
        _listenerScrollController.offset != 0) {
      _listenerScrollController.jumpTo(0);
    }
    setState(() {
      _listenerCaption = trimmed;
      _partialSpeech = '';
      _sttError = null;
      _sessionWiped = false;
      _showListenerKeyboard = false;
      if (clearInput) _listenerInputController.clear();
    });
  }

  Future<void> _toggleSpeechToText() async {
    _closeListenerKeyboard();
    if (_sttListening) {
      await _stt.stopListening();
      if (!mounted) return;
      setState(() {
        _sttListening = false;
        _partialSpeech = '';
      });
      return;
    }

    final localeCode = _activeLocaleCode(context);
    var granted = true;
    try {
      final status = await Permission.microphone.request();
      granted = status.isGranted;
    } catch (_) {
      granted = true;
    }
    if (!granted) {
      if (!mounted) return;
      setState(() {
        _sttError = 'Izin mikrofon diperlukan untuk Speech-to-Text';
      });
      return;
    }

    setState(() {
      _sttError = null;
      _sttOfflinePackMissing = false;
      _sessionWiped = false;
    });
    final ok = await _stt.startListening(
      locale: localeCode,
      continuous: true,
      preferOffline: true,
    );
    if (!mounted) return;
    setState(() {
      _sttListening = ok;
      if (!ok && _sttError == null) {
        _sttError = _stt.lastError ?? 'Speech-to-Text belum tersedia';
      }
    });
  }

  void _wipeSession() {
    HapticFeedback.heavyImpact();
    FocusManager.instance.primaryFocus?.unfocus();
    _tts.stop();
    _stt.stopListening();
    _deafInputController.clear();
    _listenerInputController.clear();
    setState(() {
      _deafMessage = '';
      _listenerCaption = '';
      _partialSpeech = '';
      _sttListening = false;
      _showListenerKeyboard = false;
      _sttError = null;
      _sessionWiped = true;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Sesi dihapus. Riwayat percakapan bersih dari memori.'),
        ),
      );
  }

  void _closeScreen() {
    _closeListenerKeyboard();
    FocusManager.instance.primaryFocus?.unfocus();
    _stt.stopListening();
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, '/jembatan');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final displayedCaption = _partialSpeech.isNotEmpty
        ? _partialSpeech
        : _listenerCaption;
    final compact = _showListenerKeyboard;

    return PopScope(
      canPop: !_showListenerKeyboard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showListenerKeyboard) {
          _closeListenerKeyboard();
        }
      },
      child: Scaffold(
        backgroundColor: p.surface,
        body: SafeArea(
          child: Column(
            children: [
              // Physical top edge keyboard rotated 180deg for Opposite Hearing Speaker
              if (_showListenerKeyboard)
                RotatedBox(
                  quarterTurns: 2,
                  child: IsyaraVirtualKeyboard(
                    controller: _listenerInputController,
                    focusNode: _listenerFocusNode,
                    accentColor: p.secondary,
                    onSubmit: () => _sendListenerMessage(
                      _listenerInputController.text,
                      clearInput: true,
                    ),
                    onClose: _closeListenerKeyboard,
                  ),
                ),

              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(compact ? 10 : 14),
                  child: Column(
                    children: [
                      // Top Half: Rotated 180deg for Opposite Hearing Speaker
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 2,
                          child: Semantics(
                            container: true,
                            label: 'Sisi Lawan Bicara',
                            child: Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(compact ? 10 : 14),
                              decoration: BoxDecoration(
                                color: p.surfaceContainer,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: p.outline, width: 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: p.outline,
                                    offset: const Offset(0, 4),
                                    blurRadius: 0,
                                  ),
                                ],
                              ),
                              child: SingleChildScrollView(
                                controller: _listenerScrollController,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          'PESAN TEMAN TULI',
                                          style: TextStyle(
                                            fontFamily: 'Nunito',
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                            color: p.secondary,
                                          ),
                                        ),
                                        _HeaderMicSttButton(
                                          listening: _sttListening,
                                          onPressed: _toggleSpeechToText,
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: compact ? 8 : 12),
                                    Text(
                                      _deafMessage.isEmpty
                                          ? (_sessionWiped
                                              ? 'Sesi dihapus.'
                                              : 'Menunggu pesan Teman Tuli...')
                                          : '"$_deafMessage"',
                                      style: TextStyle(
                                        fontFamily: 'Fredoka',
                                        fontFamilyFallback: const ['Nunito'],
                                        fontSize: compact ? 20 : 24,
                                        height: 1.2,
                                        fontWeight: FontWeight.w700,
                                        color: _deafMessage.isEmpty
                                            ? p.onSurfaceVariant
                                            : p.onSurface,
                                      ),
                                    ),
                                    SizedBox(height: compact ? 8 : 12),
                                    _InlineComposeRow(
                                      controller: _listenerInputController,
                                      focusNode: _listenerFocusNode,
                                      keyboardType: TextInputType.none,
                                      onTap: _openListenerKeyboard,
                                      hintText: 'Ketik balasan petugas...',
                                      sendLabel: 'Kirim balasan lawan bicara',
                                      accentColor: p.secondary,
                                      onSubmit: (v) => _sendListenerMessage(
                                        v,
                                        clearInput: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Builder(
                                      builder: (ctx) {
                                        final l10n =
                                            Localizations.of<AppLocalizations>(
                                          ctx,
                                          AppLocalizations,
                                        );
                                        return Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: _listenerQuickChips(l10n)
                                              .map((chip) {
                                            return _TactilePillChip(
                                              label: chip.label,
                                              onTap: () => _sendListenerMessage(
                                                chip.message,
                                              ),
                                            );
                                          }).toList(),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Center Privacy Control Bar
                      Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 6 : 10,
                        ),
                        child: Row(
                          children: [
                            IsyaraIconButton(
                              icon: Icons.close_rounded,
                              semanticLabel: 'Tutup Meja Bicara',
                              onPressed: _closeScreen,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child:
                                  _WipeSessionButton(onPressed: _wipeSession),
                            ),
                          ],
                        ),
                      ),

                      // Bottom Half: Facing Deaf User
                      Expanded(
                        child: Semantics(
                          container: true,
                          label: 'Sisi Anda',
                          child: Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(compact ? 10 : 14),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: p.primary, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: p.primaryShadow,
                                  offset: const Offset(0, 4),
                                  blurRadius: 0,
                                ),
                              ],
                            ),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'LIVE CAPTION PETUGAS',
                                        style: TextStyle(
                                          fontFamily: 'Nunito',
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                          color: p.primary,
                                        ),
                                      ),
                                      Wrap(
                                        spacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          _MiniActionIconButton(
                                            icon: _sttListening
                                                ? Icons.mic_rounded
                                                : Icons.mic_none_rounded,
                                            active: _sttListening,
                                            activeColor: p.error,
                                            semanticLabel: _sttListening
                                                ? 'Hentikan transkrip suara'
                                                : 'Aktifkan transkrip suara',
                                            onTap: _toggleSpeechToText,
                                          ),
                                          _VoiceToggleIconButton(
                                            enabled: _speakDeafMessages,
                                            onTap: () => setState(
                                              () => _speakDeafMessages =
                                                  !_speakDeafMessages,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  if (_sttListening ||
                                      _sttError != null ||
                                      _voiceOfflineUnavailable) ...[
                                    const SizedBox(height: 6),
                                    Builder(
                                      builder: (ctx) {
                                        final l10n =
                                            Localizations.of<AppLocalizations>(
                                          ctx,
                                          AppLocalizations,
                                        );
                                        final statusMsg = _sttOfflinePackMissing
                                            ? (l10n?.offlineSttUnavailable ??
                                                _sttError ??
                                                '')
                                            : (_sttError ??
                                                (_voiceOfflineUnavailable
                                                    ? (l10n?.offlineVoiceUnavailable ??
                                                        'Suara offline belum tersedia')
                                                    : 'Mendengarkan suara lawan bicara...'));
                                        return Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                statusMsg,
                                                style: TextStyle(
                                                  fontFamily: 'Nunito',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: (_sttError != null ||
                                                          _voiceOfflineUnavailable)
                                                      ? p.error
                                                      : p.primaryBright,
                                                ),
                                              ),
                                            ),
                                            if (_sttOfflinePackMissing)
                                              TextButton(
                                                onPressed: () =>
                                                    _stt.triggerModelDownload(
                                                  _activeLocaleCode(context),
                                                ),
                                                child: const Text('Download'),
                                              ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
                                  SizedBox(height: compact ? 6 : 10),
                                  Text(
                                    displayedCaption.isEmpty
                                        ? (_sessionWiped
                                            ? 'Riwayat percakapan bersih.'
                                            : 'Menunggu balasan lawan bicara...')
                                        : '"$displayedCaption"',
                                    style: TextStyle(
                                      fontFamily: 'Fredoka',
                                      fontFamilyFallback: const ['Nunito'],
                                      fontSize: compact ? 20 : 24,
                                      height: 1.2,
                                      fontWeight: FontWeight.w700,
                                      color: displayedCaption.isEmpty
                                          ? p.onSurfaceVariant
                                          : p.onSurface,
                                    ),
                                  ),
                                  SizedBox(height: compact ? 8 : 12),
                                  _InlineComposeRow(
                                    controller: _deafInputController,
                                    focusNode: _deafFocusNode,
                                    onTap: _closeListenerKeyboard,
                                    hintText: 'Ketik pesan Anda...',
                                    sendLabel: 'Kirim pesan Anda',
                                    accentColor: p.primary,
                                    onSubmit: (v) =>
                                        _sendDeafMessage(v, clearInput: true),
                                  ),
                                  const SizedBox(height: 10),
                                  Builder(
                                    builder: (ctx) {
                                      final l10n =
                                          Localizations.of<AppLocalizations>(
                                        ctx,
                                        AppLocalizations,
                                      );
                                      return Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children:
                                            _deafQuickChips(l10n).map((chip) {
                                          return _TactilePillChip(
                                            label: chip.label,
                                            isPrimary: chip.primary,
                                            onTap: () =>
                                                _sendDeafMessage(chip.message),
                                          );
                                        }).toList(),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineComposeRow extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final VoidCallback? onTap;
  final String hintText;
  final String sendLabel;
  final Color accentColor;
  final ValueChanged<String> onSubmit;

  const _InlineComposeRow({
    required this.controller,
    this.focusNode,
    this.keyboardType,
    this.onTap,
    required this.hintText,
    required this.sendLabel,
    required this.accentColor,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            showCursor: true,
            onTap: onTap,
            onTapAlwaysCalled: true,
            textInputAction: TextInputAction.send,
            onSubmitted: onSubmit,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: p.onSurface,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(color: p.onSurfaceVariant),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              filled: true,
              fillColor: p.surfaceContainer,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: p.outline, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: accentColor, width: 2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: sendLabel,
          child: InkWell(
            onTap: () => onSubmit(controller.text),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.send_rounded, size: 20, color: p.onPrimary),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderMicSttButton extends StatelessWidget {
  final bool listening;
  final VoidCallback onPressed;

  const _HeaderMicSttButton({
    required this.listening,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bg = listening ? p.error : p.secondary;
    final shadow = listening ? p.errorShadow : p.secondaryShadow;
    final fg = listening ? p.onError : p.onSecondary;

    return Semantics(
      button: true,
      label: listening ? 'Hentikan bicara' : 'Bicara untuk Live Caption',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: p.isHighContrast
                ? Border.all(color: p.outline, width: 2)
                : null,
            boxShadow: [
              BoxShadow(
                color: shadow,
                offset: const Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                listening ? Icons.stop_rounded : Icons.mic_rounded,
                size: 18,
                color: fg,
              ),
              const SizedBox(width: 6),
              Text(
                listening ? 'Stop Mic' : 'Bicara',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WipeSessionButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _WipeSessionButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: 'Akhiri dan Hapus Sesi',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: p.errorContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.error, width: 2),
            boxShadow: [
              BoxShadow(
                color: p.errorShadow,
                offset: const Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.delete_sweep_rounded,
                  size: 20, color: p.onErrorContainer),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Akhiri & Hapus Sesi',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: p.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TactilePillChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool isPrimary;

  const _TactilePillChip({
    required this.label,
    required this.onTap,
    this.isPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bg = isPrimary ? p.primaryBright : p.surface;
    final fg = isPrimary ? p.onPrimaryBright : p.onSurface;
    final border = isPrimary ? p.primaryShadow : p.outline;

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border, width: 2),
            boxShadow: [
              BoxShadow(
                color: border,
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniActionIconButton extends StatelessWidget {
  final IconData icon;
  final bool active;
  final Color activeColor;
  final String semanticLabel;
  final VoidCallback onTap;

  const _MiniActionIconButton({
    required this.icon,
    required this.active,
    required this.activeColor,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      toggled: active,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: active ? activeColor.withValues(alpha: 0.14) : p.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? activeColor : p.outline,
              width: 1.5,
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: active ? activeColor : p.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _VoiceToggleIconButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _VoiceToggleIconButton({
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return _MiniActionIconButton(
      icon: enabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
      active: enabled,
      activeColor: p.secondary,
      semanticLabel:
          enabled ? 'Suara otomatis aktif' : 'Suara otomatis nonaktif',
      onTap: onTap,
    );
  }
}
