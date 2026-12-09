import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_word.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class LessonPeragaanGerakanScreen extends StatefulWidget {
  final BisindoWord word;

  const LessonPeragaanGerakanScreen({
    super.key,
    required this.word,
  });

  @override
  State<LessonPeragaanGerakanScreen> createState() =>
      _LessonPeragaanGerakanScreenState();
}

class _LessonPeragaanGerakanScreenState
    extends State<LessonPeragaanGerakanScreen> {
  late final List<BisindoWord> _tutorialWords;
  int _currentIndex = 0;
  double _speed = 1.0;
  bool _isPlaying = true;
  bool _loop = true;

  @override
  void initState() {
    super.initState();
    List<BisindoWord> words;
    try {
      words = context.read<AppState>().buildModuleTutorialWords(widget.word);
    } catch (_) {
      words = [widget.word];
    }
    _tutorialWords = words.isEmpty ? [widget.word] : words;
  }

  BisindoWord get _activeWord =>
      _tutorialWords[_currentIndex.clamp(0, _tutorialWords.length - 1)];

  void _selectTutorial(int index) {
    final target = index.clamp(0, _tutorialWords.length - 1);
    if (target == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _currentIndex = target;
      _isPlaying = true;
    });
  }

  void _openCameraPractice() {
    Navigator.pushNamed(
      context,
      '/lesson-practice',
      arguments: widget.word,
    );
  }

  void _setSpeed(double nextSpeed) {
    HapticFeedback.selectionClick();
    setState(() {
      _speed = nextSpeed;
      _isPlaying = true;
    });
  }

  void _togglePlay() {
    HapticFeedback.selectionClick();
    setState(() => _isPlaying = !_isPlaying);
  }

  void _toggleLoop() {
    HapticFeedback.selectionClick();
    setState(() => _loop = !_loop);
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final word = _activeWord;
    final hasMultiTutorials = _tutorialWords.length > 1;
    final hasNextTutorial = _currentIndex + 1 < _tutorialWords.length;
    final double progressFactor =
        ((_currentIndex + 1) / (_tutorialWords.length + 1)).clamp(0.25, 0.85);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Task Flow Header: Close + Chunky Progress Bar + Counter / XP Counter
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.close_rounded,
                    semanticLabel: 'Tutup Pelajaran',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      label:
                          'Progres tutorial ${(progressFactor * 100).round()} persen',
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                          color: p.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.outline, width: 2),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: progressFactor,
                          child: Container(
                            decoration: BoxDecoration(
                              color: p.primaryBright,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Container(
                                height: 5,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      p.primaryHighlight.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasMultiTutorials) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${_currentIndex + 1}/${_tutorialWords.length}',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: p.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, color: p.bee, size: 22),
                      const SizedBox(width: 2),
                      Text(
                        '+${widget.word.xpReward}',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: p.onSurface,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Main Demonstration Content
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _currentIndex == 0
                          ? 'KOSAKATA BARU'
                          : 'TUTORIAL GERAKAN LAINNYA',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: p.secondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      word.label,
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    if (hasMultiTutorials) ...[
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < _tutorialWords.length; i++) ...[
                              _TutorialWordChip(
                                label: _tutorialWords[i].label,
                                selected: i == _currentIndex,
                                onTap: () => _selectTutorial(i),
                              ),
                              if (i < _tutorialWords.length - 1)
                                const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Clean Stitch Demonstration Card
                    IsyaraCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: IsyaraSignIllustration(
                                  key: ValueKey('demo_${word.id}'),
                                  word: word,
                                  speed: _speed,
                                  isPlaying: _isPlaying,
                                  loop: _loop,
                                  height: 240,
                                ),
                              ),
                              Positioned(
                                bottom: 14,
                                right: 14,
                                child: Semantics(
                                  button: true,
                                  label: _isPlaying
                                      ? 'Jeda peragaan'
                                      : 'Putar peragaan',
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: _togglePlay,
                                      customBorder: const CircleBorder(),
                                      child: Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          color: p.secondary,
                                          shape: BoxShape.circle,
                                          border: p.isHighContrast
                                              ? Border.all(
                                                  color: p.outline,
                                                  width: 2,
                                                )
                                              : null,
                                          boxShadow: [
                                            BoxShadow(
                                              color: p.secondaryShadow,
                                              offset: const Offset(0, 3),
                                              blurRadius: 0,
                                            ),
                                          ],
                                        ),
                                        child: Icon(
                                          _isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          color: p.onSecondary,
                                          size: 26,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Speed & Loop Controls Bar
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: p.surfaceContainer,
                              border: Border(
                                top: BorderSide(color: p.outline, width: 2),
                              ),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(18),
                              ),
                            ),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final spd in [0.5, 0.75, 1.0])
                                      _SpeedChipButton(
                                        label: spd == 0.75
                                            ? '0.75x'
                                            : '${spd.toStringAsFixed(1)}x',
                                        selected: _speed == spd,
                                        onTap: () => _setSpeed(spd),
                                      ),
                                  ],
                                ),
                                _LoopToggleButton(
                                  active: _loop,
                                  onTap: _toggleLoop,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Shared Hand Color Legend + Step-by-Step Sign Guide
                    SignStepsCard(word: word),
                  ],
                ),
              ),
            ),

            // Bottom Primary CTA (Next tutorial or start camera)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IsyaraTactileButton(
                    label: hasNextTutorial
                        ? 'Tutorial Berikutnya (${_tutorialWords[_currentIndex + 1].label})'
                        : 'Praktikkan dengan Kamera',
                    icon: hasNextTutorial
                        ? Icons.arrow_forward_rounded
                        : Icons.videocam_rounded,
                    fullWidth: true,
                    onPressed: hasNextTutorial
                        ? () => _selectTutorial(_currentIndex + 1)
                        : _openCameraPractice,
                  ),
                  if (hasNextTutorial) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _openCameraPractice,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: p.secondary,
                      ),
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: const Text(
                        'Langsung ke Kamera',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SpeedChipButton({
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
      label: 'Kecepatan $label',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? p.secondary : p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? p.secondaryShadow : p.outline,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: selected ? p.secondaryShadow : p.outline,
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: selected ? p.onSecondary : p.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoopToggleButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _LoopToggleButton({
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      toggled: active,
      label: 'Ulangi peragaan otomatis',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: active ? p.primaryContainer : p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? p.primaryBright : p.outline,
                width: 2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.repeat_rounded,
                  size: 18,
                  color: active ? p.onPrimaryContainer : p.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'Loop',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: active ? p.onPrimaryContainer : p.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TutorialWordChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TutorialWordChip({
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
      label: 'Tutorial kata $label',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? p.primaryContainer : p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? p.primaryBright : p.outline,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: selected ? p.primaryShadow : p.outline,
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: selected ? p.onPrimaryContainer : p.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
