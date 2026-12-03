import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/bisindo_word.dart';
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
  double _speed = 1.0;
  bool _isPlaying = true;
  bool _loop = true;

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
    final word = widget.word;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Task Flow Header: Close + Chunky Progress Bar + XP Pill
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
                      label: 'Progres pelajaran 40 persen',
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
                          widthFactor: 0.4,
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
                                  color: p.primaryHighlight.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.outline, width: 2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bolt_rounded, color: p.bee, size: 18),
                        const SizedBox(width: 4),
                        Text(
                          '+${word.xpReward} XP',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: p.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable Main Demonstration
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Word Title + Hands Pill
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'KOSAKATA BARU',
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
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceContainer,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.outline, width: 2),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.front_hand_rounded,
                                size: 18,
                                color: p.secondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                word.handsLabel,
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: p.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Elevated Demonstration Card
                    IsyaraCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: IsyaraSignIllustration(
                                  word: word,
                                  speed: _speed,
                                  isPlaying: _isPlaying,
                                  loop: _loop,
                                  height: 220,
                                ),
                              ),
                              Positioned(
                                bottom: 12,
                                right: 12,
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
                                      spacing: 6,
                                      runSpacing: 6,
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
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: p.outline, width: 1.5),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        size: 20,
                                        color: p.secondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          word.description,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(color: p.onSurface),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Primary CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: IsyaraTactileButton(
                label: 'Praktikkan dengan Kamera',
                icon: Icons.videocam_rounded,
                fullWidth: true,
                onPressed: () => Navigator.pushNamed(
                  context,
                  '/lesson-practice',
                  arguments: word,
                ),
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
            constraints: const BoxConstraints(minHeight: 48, minWidth: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.center,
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
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: selected ? p.onSecondary : p.onSurface,
              ),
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
