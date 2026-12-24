import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../l10n/app_localizations.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/gloss_rewriter_service.dart';
import '../services/screen_wakelock_service.dart';
import '../services/sign_recognition_service.dart';
import '../services/tts_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_camera_viewport.dart';
import '../widgets/isyara_components.dart';

class ModeJembatanKomunikasiScreen extends StatefulWidget {
  final bool embedded;
  final bool isTabActive;

  const ModeJembatanKomunikasiScreen({
    super.key,
    this.embedded = false,
    this.isTabActive = true,
  });

  @override
  State<ModeJembatanKomunikasiScreen> createState() =>
      _ModeJembatanKomunikasiScreenState();
}

class _ModeJembatanKomunikasiScreenState
    extends State<ModeJembatanKomunikasiScreen> {
  String get _activeLocaleCode =>
      _readOrNull(() => context.read<AppState>().settings.appLocaleCode) ??
      'id-ID';

  String get _activeSignSystemId =>
      _readOrNull(() => context.read<AppState>().settings.signSystemId) ??
      'bisindo';

  List<String> _localizedQuickPhrases(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return [
      l10n?.bridgeQuickHello ?? 'Halo',
      l10n?.bridgeQuickThankYou ?? 'Terima Kasih',
      l10n?.bridgeQuickHelp ?? 'Tolong',
    ];
  }

  int _activeTab = 0;

  SignRecognitionService? _recognitionService;
  late GlossRewriterService _rewriter;
  late TtsService _tts;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _wakelockHeld = false;
  final List<String> _glossTokens = [];
  NmmMarker _lastNmm = NmmMarker.neutral;
  String _translatedText = '';
  String? _lastStreamGloss;
  DateTime? _lastStreamAt;

  StreamSubscription<SignRecognitionResult>? _resultSub;

  late final TextEditingController _textController;
  List<({String display, BisindoWord word})> _sequenceItems = const [];
  int _activeWordIndex = 0;
  double _playbackSpeed = 1.0;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: 'Tolong saya');
    _rewriter = _readOrFallback(
      () => context.read<GlossRewriterService>(),
      fallback: GlossRewriterService(),
    );
    _tts = _readOrFallback(
      () => context.read<TtsService>(),
      fallback: TtsService(),
    );
    _recognitionService =
        _readOrNull(() => context.read<SignRecognitionService>());

    _syncTextToSign(_textController.text);
    _attachRecognitionStreams();
    if (widget.isTabActive && _activeTab == 0) {
      _initServicesAndCamera();
    }
  }

  @override
  void didUpdateWidget(covariant ModeJembatanKomunikasiScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isTabActive != widget.isTabActive) {
      if (widget.isTabActive && _activeTab == 0) {
        _initServicesAndCamera();
      } else if (!widget.isTabActive) {
        _releaseCamera();
      }
    }
  }

  T _readOrFallback<T>(T Function() reader, {required T fallback}) {
    try {
      return reader();
    } catch (_) {
      return fallback;
    }
  }

  T? _readOrNull<T>(T Function() reader) {
    try {
      return reader();
    } catch (_) {
      return null;
    }
  }

  void _attachRecognitionStreams() {
    final service = _recognitionService;
    if (service == null) return;

    _resultSub = service.resultStream.listen((result) {
      if (!mounted) return;
      final now = DateTime.now();
      final isDuplicate = _lastStreamGloss == result.gloss &&
          _lastStreamAt != null &&
          now.difference(_lastStreamAt!).inMilliseconds < 1200;
      if (isDuplicate) return;

      _lastStreamGloss = result.gloss;
      _lastStreamAt = now;
      _appendGlossToken(result.gloss, nmm: result.nmm);
    });
  }

  Future<void> _initServicesAndCamera() async {
    if (!widget.isTabActive || _activeTab != 0) return;
    if (!_wakelockHeld) {
      _wakelockHeld = true;
      unawaited(ScreenWakelockService.acquireCameraWakelock());
    }
    if (_cameraController != null && _cameraReady) return;
    final service = _recognitionService;
    if (service != null) {
      try {
        await service.init();
        if (mounted) {
          final appState = _readOrNull(() => context.read<AppState>());
          await service.setActiveSignSystem(
            appState?.settings.signSystemId ?? 'bisindo',
          );
          service.updateConfig(
            adaptivePace: appState?.settings.adaptivePace ?? true,
            customDialects: appState?.customDialects,
            targetWord: null,
            swapHandedness: appState?.settings.swapHandedness ?? false,
          );
        }
      } catch (_) {}
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty || !mounted || !widget.isTabActive || _activeTab != 0) {
        if (mounted) setState(() => _cameraReady = false);
        return;
      }

      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      await controller.initialize();
      if (!mounted || !widget.isTabActive || _activeTab != 0) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() => _cameraReady = true);
      if (!_wakelockHeld) {
        _wakelockHeld = true;
        unawaited(ScreenWakelockService.acquireCameraWakelock());
      }

      try {
        await controller.startImageStream((image) {
          _recognitionService?.processCameraImage(
            image,
            front.sensorOrientation,
            isFrontCamera: front.lensDirection == CameraLensDirection.front,
          );
        });
      } catch (_) {}
    } catch (_) {
      if (mounted) setState(() => _cameraReady = false);
    }
  }

  Future<void> _releaseCamera() async {
    if (_wakelockHeld) {
      _wakelockHeld = false;
      unawaited(ScreenWakelockService.releaseCameraWakelock());
    }
    final cam = _cameraController;
    _cameraController = null;
    if (mounted) {
      setState(() => _cameraReady = false);
    }
    if (cam != null) {
      try {
        if (cam.value.isStreamingImages) {
          await cam.stopImageStream();
        }
      } catch (_) {}
      try {
        await cam.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    if (_wakelockHeld) {
      _wakelockHeld = false;
      unawaited(ScreenWakelockService.releaseCameraWakelock());
    }
    _resultSub?.cancel();
    final cam = _cameraController;
    _cameraController = null;
    if (cam != null) {
      try {
        if (cam.value.isStreamingImages) {
          cam.stopImageStream();
        }
      } catch (_) {}
      cam.dispose();
    }
    _textController.dispose();
    super.dispose();
  }

  void _appendGlossToken(String gloss, {NmmMarker? nmm}) {
    final normalized = gloss.trim().toUpperCase();
    if (normalized.isEmpty) return;

    setState(() {
      if (_glossTokens.length >= 12) {
        _glossTokens.removeAt(0);
      }
      _glossTokens.add(normalized);
      if (nmm != null && nmm != NmmMarker.neutral) {
        _lastNmm = nmm;
      } else if (_glossTokens.length == 1 && nmm != null) {
        _lastNmm = nmm;
      }
      _translatedText = _rewriter.rewriteSignToText(
        _glossTokens,
        signSystemId: _activeSignSystemId,
        appLocaleCode: _activeLocaleCode,
        nmm: _lastNmm,
      );
    });
  }

  void _clearTranslation() {
    HapticFeedback.lightImpact();
    _recognitionService?.clearBuffer();
    setState(() {
      _glossTokens.clear();
      _lastNmm = NmmMarker.neutral;
      _translatedText = '';
      _lastStreamGloss = null;
      _lastStreamAt = null;
    });
  }

  Future<void> _speakTranslation() async {
    final text = _translatedText.trim();
    if (text.isEmpty) return;
    HapticFeedback.mediumImpact();
    await _tts.speak(text, appLocaleCode: _activeLocaleCode);
  }

  void _syncTextToSign(String raw) {
    final items = _buildSignSequence(raw);
    setState(() {
      _sequenceItems = items;
      _activeWordIndex = 0;
    });
  }

  void _advanceSequenceWord() {
    if (!mounted || _sequenceItems.length <= 1) return;
    setState(() {
      _activeWordIndex = (_activeWordIndex + 1) % _sequenceItems.length;
    });
  }

  List<({String display, BisindoWord word})> _buildSignSequence(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return const [];

    final sysId = _activeSignSystemId;
    final localeCode = _activeLocaleCode;
    final conceptIds = _rewriter.rewriteTextToConceptIds(
      cleaned,
      appLocaleCode: localeCode,
      signSystemId: sysId,
    );
    if (conceptIds.isNotEmpty) {
      final catalog = SignSystemCatalog.wordsFor(sysId);
      final items = <({String display, BisindoWord word})>[];
      for (final cid in conceptIds) {
        final found = catalog.where((w) => w.conceptId == cid).toList();
        if (found.isNotEmpty) {
          final w = found.first;
          items.add((display: w.labelForLocale(localeCode), word: w));
        } else {
          final cap = _capitalizeDisplay(cid.replaceAll('_', ' '));
          items.add((
            display: cap,
            word: BisindoWord(
              conceptId: 'preview_$cid',
              signSystemId: sysId,
              label: cap,
              gloss: cid.toUpperCase(),
              unitId: 'preview',
              category: WordCategory.umum,
              handsRequired: 1,
              description: '',
              coachingTip: '',
              iconKey: 'sign_language',
              trajectoryPoints: const [
                Offset(0.38, 0.56),
                Offset(0.50, 0.44),
                Offset(0.62, 0.52),
              ],
            ),
          ));
        }
      }
      if (items.isNotEmpty) return items;
    }

    final tokens = cleaned
        .split(' ')
        .map((t) => t.replaceAll(RegExp(r'^[^\w]+|[^\w]+$'), ''))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const [];

    final items = <({String display, BisindoWord word})>[];
    var i = 0;
    while (i < tokens.length) {
      if (i + 1 < tokens.length) {
        final pairLower = '${tokens[i].toLowerCase()} ${tokens[i + 1].toLowerCase()}';
        final pairMatch =
            SignSystemCatalog.findByLabelOrGloss(pairLower, signSystemId: sysId);
        if (pairMatch != null) {
          items.add((
            display: _capitalizeDisplay('${tokens[i]} ${tokens[i + 1]}'),
            word: pairMatch,
          ));
          i += 2;
          continue;
        }
      }

      final single = tokens[i];
      final lower = single.toLowerCase();
      BisindoWord? match =
          SignSystemCatalog.findByLabelOrGloss(lower, signSystemId: sysId);
      if (match == null && (lower == 'dimana' || lower == 'mana')) {
        match = SignSystemCatalog.findByLabelOrGloss('di mana', signSystemId: sysId);
      } else if (match == null && lower == 'membantu') {
        match = SignSystemCatalog.findByLabelOrGloss('tolong', signSystemId: sysId);
      } else if (match == null && lower == 'mencari') {
        match = SignSystemCatalog.findByLabelOrGloss('cari', signSystemId: sysId);
      }

      final display = _capitalizeDisplay(single);
      final word = match ??
          BisindoWord(
            conceptId: 'preview_${lower.replaceAll(' ', '_')}',
            signSystemId: sysId,
            label: display,
            gloss: single.toUpperCase(),
            unitId: 'preview',
            category: WordCategory.umum,
            handsRequired: 1,
            description: '',
            coachingTip: '',
            iconKey: 'sign_language',
            trajectoryPoints: const [
              Offset(0.38, 0.56),
              Offset(0.50, 0.44),
              Offset(0.62, 0.52),
            ],
          );
      items.add((display: display, word: word));
      i += 1;
    }

    return items;
  }

  static String _capitalizeDisplay(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return '';
    return lower
        .split(' ')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  BisindoWord _resolvePreviewWord() {
    if (_sequenceItems.isEmpty) {
      return SignSystemCatalog.findById(
        'terima_kasih',
        signSystemId: _activeSignSystemId,
      );
    }
    final safeIdx = _activeWordIndex.clamp(0, _sequenceItems.length - 1);
    return _sequenceItems[safeIdx].word;
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = _readOrNull(() => context.watch<AppState>());
    final showSkeleton = appState?.settings.skeletonOverlay ?? true;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        top: !widget.embedded,
        bottom: false,
        child: Column(
          children: [
            if (!widget.embedded) const IsyaraGamifiedHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildModeSwitcher(p),
                    const SizedBox(height: 16),
                    if (_activeTab == 0)
                      _buildSignToTextPanel(p, showSkeleton)
                    else
                      _buildTextToSignPanel(p),
                  ],
                ),
              ),
            ),
            if (!widget.embedded) const IsyaraBottomNav(activeIndex: 1),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSwitcher(IsyaraPalette p) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTabButton(
              label: 'Isyarat → Teks',
              selected: _activeTab == 0,
              onTap: () {
                setState(() => _activeTab = 0);
                _initServicesAndCamera();
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _ModeTabButton(
              label: 'Teks → Isyarat',
              selected: _activeTab == 1,
              onTap: () {
                setState(() => _activeTab = 1);
                _releaseCamera();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignToTextPanel(IsyaraPalette p, bool showSkeleton) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Unobstructed Camera Viewport
        IsyaraCameraViewport(
          controller: _cameraController,
          isReady: _cameraReady,
          height: 224,
          borderColor: p.outline,
          borderWidth: 2,
          landmarkListenable: _recognitionService?.latestFrameNotifier,
          showSkeleton: showSkeleton,
        ),
        const SizedBox(height: 16),

        // Large High-Contrast Sign-to-Text Output Card (exact Stitch layout)
        IsyaraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TERJEMAHAN LIVE',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: p.secondary,
                    ),
                  ),
                  _ClearTextButton(onPressed: _clearTranslation),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _translatedText.isEmpty ? '...' : '"$_translatedText"',
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontFamilyFallback: const ['Nunito'],
                  fontSize: 28,
                  height: 1.22,
                  fontWeight: FontWeight.w700,
                  color: _translatedText.isEmpty
                      ? p.onSurfaceVariant
                      : p.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              IsyaraTactileButton(
                label: 'Bacakan Suara',
                icon: Icons.volume_up_rounded,
                fullWidth: true,
                backgroundColor: p.secondary,
                shadowColor: p.secondaryShadow,
                textColor: p.onSecondary,
                onPressed: _speakTranslation,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ShortcutActionButton(
                      label: 'Meja Bicara',
                      icon: Icons.screen_rotation_rounded,
                      iconColor: p.primary,
                      onPressed: () =>
                          Navigator.pushNamed(context, '/meja-bicara'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShortcutActionButton(
                      label: 'FeelSound',
                      icon: Icons.graphic_eq_rounded,
                      iconColor: p.streak,
                      onPressed: () =>
                          Navigator.pushNamed(context, '/feelsound'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTextToSignPanel(IsyaraPalette p) {
    final previewWord = _resolvePreviewWord();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Quick Phrase Buttons
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _localizedQuickPhrases(context).map((phrase) {
            return _QuickPhraseButton(
              label: phrase,
              onTap: () {
                HapticFeedback.selectionClick();
                _textController.text = phrase;
                _textController.selection = TextSelection.fromPosition(
                  TextPosition(offset: phrase.length),
                );
                _syncTextToSign(phrase);
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 12),

        // Text Input
        TextField(
          controller: _textController,
          onChanged: _syncTextToSign,
          textInputAction: TextInputAction.done,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: p.onSurface,
          ),
          decoration: InputDecoration(
            hintText: 'Ketik pesan...',
            hintStyle: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: p.onSurfaceVariant,
            ),
            filled: true,
            fillColor: p.surfaceContainer,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            suffixIcon: _textController.text.isEmpty
                ? null
                : IconButton(
                    icon: Icon(Icons.clear_rounded, color: p.onSurfaceVariant),
                    tooltip: 'Hapus input',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () {
                      _textController.clear();
                      _syncTextToSign('');
                    },
                  ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.outline, width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.secondary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Sign Playback Card (no extra descriptive paragraph)
        IsyaraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IsyaraSignIllustration(
                word: previewWord,
                speed: _playbackSpeed,
                isPlaying: true,
                loop: _sequenceItems.length <= 1,
                height: 200,
                onCycleComplete:
                    _sequenceItems.length > 1 ? _advanceSequenceWord : null,
              ),
              if (_sequenceItems.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: List.generate(
                    (_activeWordIndex + 1).clamp(1, _sequenceItems.length),
                    (index) {
                      final isCurrent = index == _activeWordIndex;
                      final item = _sequenceItems[index];
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _activeWordIndex = index);
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Text(
                            item.display,
                            style: TextStyle(
                              fontFamily: 'Fredoka',
                              fontFamilyFallback: const ['Nunito'],
                              fontSize: isCurrent ? 22 : 20,
                              fontWeight: FontWeight.w700,
                              color: isCurrent
                                  ? p.secondary
                                  : p.onSurfaceVariant.withValues(alpha: 0.65),
                              decoration: isCurrent
                                  ? TextDecoration.underline
                                  : null,
                              decorationColor: p.secondary,
                              decorationThickness: 2.5,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [0.5, 0.75, 1.0].map((speed) {
                  final active = (_playbackSpeed - speed).abs() < 0.01;
                  final label = speed == 1.0 ? '1.0x' : '${speed}x';
                  return Semantics(
                    button: true,
                    selected: active,
                    label: 'Kecepatan $label',
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _playbackSpeed = speed);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: 48,
                          minWidth: 64,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: active ? p.secondary : p.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: active ? p.secondaryShadow : p.outline,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: active ? p.secondaryShadow : p.outline,
                              offset: const Offset(0, 3),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: active ? p.onSecondary : p.onSurface,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? p.secondary : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: selected && p.isHighContrast
                ? Border.all(color: p.outline, width: 2)
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: p.secondaryShadow,
                      offset: const Offset(0, 4),
                      blurRadius: 0,
                    ),
                  ]
                : const [],
          ),
          alignment: Alignment.center,
          child: Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: selected ? p.onSecondary : p.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ClearTextButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ClearTextButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: 'Hapus teks',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.outline, width: 1.5),
          ),
          alignment: Alignment.center,
          child: Text(
            'Hapus',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: p.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ShortcutActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onPressed;

  const _ShortcutActionButton({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.outline, width: 2),
            boxShadow: [
              BoxShadow(
                color: p.outline,
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: p.onSurface,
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

class _QuickPhraseButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickPhraseButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.outline, width: 2),
            boxShadow: [
              BoxShadow(
                color: p.outline,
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
              color: p.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
