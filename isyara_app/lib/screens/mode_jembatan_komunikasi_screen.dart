import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/gloss_rewriter_service.dart';
import '../services/sign_recognition_service.dart';
import '../services/tts_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class ModeJembatanKomunikasiScreen extends StatefulWidget {
  const ModeJembatanKomunikasiScreen({super.key});

  @override
  State<ModeJembatanKomunikasiScreen> createState() =>
      _ModeJembatanKomunikasiScreenState();
}

class _ModeJembatanKomunikasiScreenState
    extends State<ModeJembatanKomunikasiScreen> {
  static const List<String> _quickPhrases = [
    'Halo',
    'Terima Kasih',
    'Tolong',
    'Maaf',
    'Permisi',
  ];

  static const List<({String label, String gloss, NmmMarker nmm})>
      _demoGlossChips = [
    (label: 'Halo', gloss: 'HALO', nmm: NmmMarker.neutral),
    (label: 'Permisi', gloss: 'PERMISI', nmm: NmmMarker.neutral),
    (label: 'Di Mana', gloss: 'DIMANA', nmm: NmmMarker.question),
    (label: 'Terima Kasih', gloss: 'TERIMA KASIH', nmm: NmmMarker.neutral),
    (label: 'Tolong', gloss: 'TOLONG', nmm: NmmMarker.neutral),
    (label: 'Tidak', gloss: 'TIDAK', nmm: NmmMarker.negation),
  ];

  static const List<String> _simulationCycleIds = [
    'permisi',
    'dimana',
    'terima_kasih',
    'tolong',
  ];

  int _activeTab = 0;

  // Services
  SignRecognitionService? _recognitionService;
  late GlossRewriterService _rewriter;
  late TtsService _tts;

  // Camera & Live Sign-to-Text state
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _cameraAttempted = false;
  List<Offset> _latestHandPoints = const [];
  final List<String> _glossTokens = [];
  NmmMarker _lastNmm = NmmMarker.neutral;
  String _translatedText = '';
  String? _lastStreamGloss;
  DateTime? _lastStreamAt;
  bool _isSimulating = false;
  int _simulationIndex = 0;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  StreamSubscription<SignRecognitionResult>? _resultSub;

  // Text-to-Sign state
  late final TextEditingController _textController;
  List<String> _outputGlosses = const [];
  int _selectedGlossIndex = 0;
  double _playbackSpeed = 1.0;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: 'Terima kasih banyak');
    _rewriter = _readOrFallback(() => context.read<GlossRewriterService>(),
        fallback: GlossRewriterService());
    _tts = _readOrFallback(() => context.read<TtsService>(),
        fallback: TtsService());
    _recognitionService = _readOrNull(() => context.read<SignRecognitionService>());

    _syncTextToSign(_textController.text);
    _attachRecognitionStreams();
    _initServicesAndCamera();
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

    _landmarkSub = service.landmarkStream.listen((frame) {
      if (!mounted) return;
      setState(() {
        _latestHandPoints = frame.handPoints2D;
      });
    });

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
    final service = _recognitionService;
    if (service != null) {
      try {
        await service.init();
        if (mounted) {
          final appState = _readOrNull(() => context.read<AppState>());
          service.updateConfig(
            adaptivePace: appState?.settings.adaptivePace ?? true,
            customDialects: appState?.customDialects,
            targetWord: null,
          );
        }
      } catch (_) {}
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _cameraReady = false;
            _cameraAttempted = true;
          });
        }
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
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() {
        _cameraReady = true;
        _cameraAttempted = true;
      });

      try {
        await controller.startImageStream((image) {
          _recognitionService?.processCameraImage(
            image,
            front.sensorOrientation,
          );
        });
      } catch (_) {}
    } catch (_) {
      if (mounted) {
        setState(() {
          _cameraReady = false;
          _cameraAttempted = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _landmarkSub?.cancel();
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
      _translatedText = _rewriter.rewriteGlossToIndonesian(
        _glossTokens,
        nmm: _lastNmm,
      );
    });
  }

  Future<void> _simulateSign({
    BisindoWord? word,
    String? fallbackGloss,
    NmmMarker? overrideNmm,
  }) async {
    if (_isSimulating) return;
    setState(() => _isSimulating = true);
    HapticFeedback.selectionClick();

    final target = word ??
        BisindoCurriculum.findById(
          _simulationCycleIds[_simulationIndex % _simulationCycleIds.length],
        );
    if (word == null) {
      _simulationIndex++;
    }

    try {
      final service = _recognitionService;
      if (service != null) {
        final beforeCount = _glossTokens.length;
        // Clear duplicate throttle so explicit simulation taps always register.
        _lastStreamGloss = null;
        final res = await service.runInteractivePreviewCheck(
          targetWord: target,
          overrideNmm: overrideNmm,
        );
        if (mounted && _glossTokens.length == beforeCount) {
          _appendGlossToken(
            fallbackGloss ?? res.gloss,
            nmm: overrideNmm ?? res.nmm,
          );
        }
      } else {
        _appendGlossToken(
          fallbackGloss ?? target.gloss,
          nmm: overrideNmm ?? target.expectedNmm,
        );
      }
    } catch (_) {
      _appendGlossToken(
        fallbackGloss ?? target.gloss,
        nmm: overrideNmm ?? target.expectedNmm,
      );
    } finally {
      if (mounted) {
        setState(() => _isSimulating = false);
      }
    }
  }

  void _clearTranslation() {
    HapticFeedback.lightImpact();
    _recognitionService?.clearBuffer();
    setState(() {
      _glossTokens.clear();
      _lastNmm = NmmMarker.neutral;
      _translatedText = '';
      _latestHandPoints = const [];
      _lastStreamGloss = null;
      _lastStreamAt = null;
    });
  }

  Future<void> _speakTranslation() async {
    final text = _translatedText.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Peragakan atau simulasi isyarat terlebih dahulu.'),
        ),
      );
      return;
    }
    HapticFeedback.mediumImpact();
    await _tts.speak(text);
  }

  void _syncTextToSign(String raw) {
    final glosses = _rewriter.rewriteIndonesianToGloss(raw);
    setState(() {
      _outputGlosses = glosses;
      if (_selectedGlossIndex >= _outputGlosses.length) {
        _selectedGlossIndex = 0;
      }
    });
  }

  BisindoWord _resolvePreviewWord() {
    if (_outputGlosses.isEmpty) {
      return BisindoCurriculum.findById('terima_kasih');
    }
    final idx = _selectedGlossIndex.clamp(0, _outputGlosses.length - 1);
    final gloss = _outputGlosses[idx];
    final match = BisindoCurriculum.findByLabelOrGloss(gloss);
    if (match != null) return match;

    return BisindoWord(
      id: 'preview_${gloss.toLowerCase()}',
      label: gloss,
      gloss: gloss,
      unitId: 'preview',
      category: WordCategory.umum,
      handsRequired: 1,
      description: 'Peragaan isyarat untuk kata "$gloss".',
      coachingTip: 'Peragakan dengan jelas di depan tubuh.',
      iconKey: 'sign_language',
      trajectoryPoints: const [
        Offset(0.35, 0.56),
        Offset(0.50, 0.44),
        Offset(0.65, 0.52),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = _readOrNull(() => context.watch<AppState>());
    final showSkeleton = appState?.settings.skeletonOverlay ?? true;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            const IsyaraGamifiedHeader(),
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
            const IsyaraBottomNav(activeIndex: 1),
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
              label: 'Isyara → Teks',
              selected: _activeTab == 0,
              onTap: () => setState(() => _activeTab = 0),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _ModeTabButton(
              label: 'Teks → Isyarat',
              selected: _activeTab == 1,
              onTap: () => setState(() => _activeTab = 1),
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
        // Camera Viewport + Privacy Badge + Skeleton Overlay
        Container(
          height: 216,
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.outline, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_cameraReady && _cameraController != null)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _cameraController!.value.previewSize?.height ?? 320,
                    height: _cameraController!.value.previewSize?.width ?? 240,
                    child: CameraPreview(_cameraController!),
                  ),
                )
              else
                _buildCameraFallback(p),
              if (showSkeleton && _latestHandPoints.isNotEmpty)
                IgnorePointer(
                  child: CustomPaint(
                    painter: _HandPointsOverlayPainter(
                      points: _latestHandPoints,
                      color: p.primaryBright,
                    ),
                  ),
                ),
              const Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: IsyaraPrivacyBadge(),
                ),
              ),
            ],
          ),
        ),
        if (!_cameraReady) ...[
          const SizedBox(height: 12),
          _buildSimulationBar(p),
        ],
        const SizedBox(height: 16),
        // High-Contrast Sign-to-Text Output Card
        IsyaraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                      _NmmBadge(nmm: _lastNmm),
                    ],
                  ),
                  _ClearTextButton(onPressed: _clearTranslation),
                ],
              ),
              if (_glossTokens.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _glossTokens
                      .map(
                        (token) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceContainer,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.outline, width: 1.5),
                          ),
                          child: Text(
                            token,
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: p.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _translatedText.isEmpty
                    ? 'Peragakan isyarat di kamera untuk diterjemahkan.'
                    : '"$_translatedText"',
                style: TextStyle(
                  fontFamily: 'Fredoka',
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

  Widget _buildCameraFallback(IsyaraPalette p) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.sign_language_rounded,
              size: 40,
              color: p.secondary,
            ),
            const SizedBox(height: 8),
            Text(
              _cameraAttempted
                  ? 'Kamera tidak tersedia — gunakan Simulasi Isyarat'
                  : 'Menyiapkan kamera on-device...',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: p.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimulationBar(IsyaraPalette p) {
    return IsyaraCard(
      backgroundColor: p.surfaceContainer,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IsyaraTactileButton(
            label: _isSimulating ? 'Memproses Isyarat...' : 'Simulasi Isyarat',
            icon: Icons.play_circle_fill_rounded,
            fullWidth: true,
            backgroundColor: p.primary,
            shadowColor: p.primaryShadow,
            textColor: p.onPrimary,
            onPressed: _isSimulating ? null : () => _simulateSign(),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _demoGlossChips.map((chip) {
              return _DemoGlossChip(
                label: chip.label,
                onTap: () {
                  final match = BisindoCurriculum.findByLabelOrGloss(chip.gloss);
                  _simulateSign(
                    word: match,
                    fallbackGloss: chip.gloss,
                    overrideNmm: chip.nmm,
                  );
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTextToSignPanel(IsyaraPalette p) {
    final previewWord = _resolvePreviewWord();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Quick Phrase Chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _quickPhrases.map((phrase) {
            return _DemoGlossChip(
              label: phrase,
              onTap: () {
                HapticFeedback.selectionClick();
                _textController.text = phrase;
                _textController.selection = TextSelection.fromPosition(
                  TextPosition(offset: phrase.length),
                );
                _selectedGlossIndex = 0;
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
        const SizedBox(height: 12),
        // Ordered BISINDO Gloss Sequence
        if (_outputGlosses.isNotEmpty) ...[
          Text(
            'URUTAN GLOSS BISINDO',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: p.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_outputGlosses.length, (i) {
              final selected = i == _selectedGlossIndex;
              final gloss = _outputGlosses[i];
              return Semantics(
                button: true,
                selected: selected,
                label: 'Pratinjau isyarat $gloss',
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedGlossIndex = i);
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? p.primaryContainer : p.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? p.primaryBright : p.outline,
                        width: 2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${i + 1}. $gloss',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? p.onPrimaryContainer
                                : p.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
        ],
        // Sign Playback Card
        IsyaraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IsyaraSignIllustration(
                word: previewWord,
                speed: _playbackSpeed,
                isPlaying: true,
                loop: true,
                height: 200,
              ),
              const SizedBox(height: 8),
              Text(
                previewWord.description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.onSurfaceVariant,
                ),
              ),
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

class _NmmBadge extends StatelessWidget {
  final NmmMarker nmm;

  const _NmmBadge({required this.nmm});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final (String label, Color bg, Color fg) = switch (nmm) {
      NmmMarker.question => ('Tanya (?)', p.beetle, p.onBeetle),
      NmmMarker.negation => ('Negasi (X)', p.errorContainer, p.onErrorContainer),
      NmmMarker.neutral => ('Netral', p.surfaceContainer, p.onSurfaceVariant),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: p.isHighContrast ? Border.all(color: p.outline, width: 1.5) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: fg,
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

class _DemoGlossChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DemoGlossChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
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
            color: p.surface,
            borderRadius: BorderRadius.circular(999),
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

class _HandPointsOverlayPainter extends CustomPainter {
  final List<Offset> points;
  final Color color;

  const _HandPointsOverlayPainter({
    required this.points,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()..color = color;
    final strokePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final pt in points) {
      final offset = Offset(pt.dx * size.width, pt.dy * size.height);
      canvas.drawCircle(offset, 5, fillPaint);
      canvas.drawCircle(offset, 5, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HandPointsOverlayPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.color != color;
  }
}
