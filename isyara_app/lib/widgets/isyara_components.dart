import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_handshape.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import 'hand_3d_painter.dart';
import 'human_sign_video_player.dart';
import 'rigged_hand_3d_viewer.dart';

/// Maps string icon keys from BisindoCurriculum to Material Icons.
IconData isyaraIconFromKey(String key) {
  switch (key) {
    case 'waving_hand':
      return Icons.waving_hand_rounded;
    case 'volunteer_activism':
      return Icons.volunteer_activism_rounded;
    case 'front_hand':
      return Icons.front_hand_rounded;
    case 'pan_tool':
      return Icons.pan_tool_rounded;
    case 'support':
      return Icons.support_rounded;
    case 'wb_sunny':
      return Icons.wb_sunny_rounded;
    case 'person':
      return Icons.person_rounded;
    case 'group':
      return Icons.group_rounded;
    case 'family_restroom':
      return Icons.family_restroom_rounded;
    case 'face_3':
      return Icons.face_3_rounded;
    case 'face_6':
      return Icons.face_6_rounded;
    case 'badge':
      return Icons.badge_rounded;
    case 'school':
      return Icons.school_rounded;
    case 'help':
      return Icons.help_rounded;
    case 'location_on':
      return Icons.location_on_rounded;
    case 'schedule':
      return Icons.schedule_rounded;
    case 'person_search':
      return Icons.person_search_rounded;
    case 'search':
      return Icons.search_rounded;
    case 'directions_transit':
      return Icons.directions_transit_rounded;
    case 'login':
      return Icons.login_rounded;
    case 'train':
      return Icons.train_rounded;
    case 'local_hospital':
      return Icons.local_hospital_rounded;
    default:
      return Icons.sign_language_rounded;
  }
}

/// Signature Duolingo-style 3D tactile pressable button with >= 52dp height.
class IsyaraTactileButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? shadowColor;
  final Color? textColor;
  final Color? borderColor;
  final IconData? icon;
  final bool fullWidth;
  final double minHeight;

  const IsyaraTactileButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.backgroundColor,
    this.shadowColor,
    this.textColor,
    this.borderColor,
    this.icon,
    this.fullWidth = false,
    this.minHeight = 52,
  });

  @override
  State<IsyaraTactileButton> createState() => _IsyaraTactileButtonState();
}

class _IsyaraTactileButtonState extends State<IsyaraTactileButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bool enabled = widget.onPressed != null;
    final Color bg =
        enabled ? (widget.backgroundColor ?? p.primary) : p.surfaceContainer;
    final Color shd =
        enabled ? (widget.shadowColor ?? p.primaryShadow) : p.outline;
    final Color fg = enabled ? (widget.textColor ?? p.onPrimary) : p.disabled;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    final child = AnimatedContainer(
      duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 80),
      transform: Matrix4.translationValues(0, _isPressed ? 4 : 0, 0),
      constraints: BoxConstraints(minHeight: widget.minHeight, minWidth: 48),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: widget.borderColor != null
            ? Border.all(color: widget.borderColor!, width: 2)
            : (p.isHighContrast ? Border.all(color: p.outline, width: 2) : null),
        boxShadow: _isPressed
            ? const []
            : [BoxShadow(color: shd, offset: const Offset(0, 4), blurRadius: 0)],
      ),
      child: Row(
        mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, color: fg, size: 20),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              widget.label.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontFamily: 'Nunito',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _isPressed = true) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _isPressed = false);
              HapticFeedback.lightImpact();
              widget.onPressed?.call();
            }
          : null,
      onTapCancel: enabled ? () => setState(() => _isPressed = false) : null,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.label,
        child: child,
      ),
    );
  }
}

/// 48x48dp minimum touch target tactile icon button.
class IsyaraIconButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? iconColor;
  final Color? borderColor;

  const IsyaraIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.backgroundColor,
    this.iconColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: backgroundColor ?? p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor ?? p.outline, width: 2),
            boxShadow: [
              BoxShadow(
                color: borderColor ?? p.outline,
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Icon(icon, color: iconColor ?? p.onSurface, size: 24),
        ),
      ),
    );
  }
}

/// Structural 2px-bordered card with optional 4px bottom tactile lip.
class IsyaraCard extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? shadowColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const IsyaraCard({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.shadowColor,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor ?? p.outline, width: 2),
        boxShadow: [
          BoxShadow(
            color: shadowColor ?? borderColor ?? p.outline,
            offset: const Offset(0, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: child,
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: box,
      ),
    );
  }
}

/// Shared Duolingo-style Top Bar: tappable Streak & Leaderboard counters, Accessibility button.
class IsyaraGamifiedHeader extends StatelessWidget {
  const IsyaraGamifiedHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final hasStreak = appState.streak > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.outline, width: 2)),
      ),
      child: Row(
        children: [
          _HeaderMetricButton(
            icon: Icons.local_fire_department_rounded,
            iconColor: hasStreak ? p.streak : p.disabled,
            value: '${appState.streak}',
            valueColor: hasStreak ? p.streak : p.onSurfaceVariant,
            semanticLabel: 'Streak ${appState.streak} hari',
            onTap: () => Navigator.pushNamed(context, '/streak'),
          ),
          const SizedBox(width: 12),
          _HeaderMetricButton(
            icon: Icons.emoji_events_rounded,
            iconColor: p.bee,
            value: '${appState.xp}',
            valueColor: p.onSurface,
            semanticLabel: '${appState.xp} XP, Papan Peringkat',
            onTap: () => Navigator.pushNamed(context, '/leaderboard'),
          ),
          const Spacer(),
          IsyaraIconButton(
            icon: Icons.accessibility_new_rounded,
            semanticLabel: 'Pengaturan Aksesibilitas',
            onPressed: () => Navigator.pushNamed(context, '/aksesibilitas'),
          ),
        ],
      ),
    );
  }
}

class _HeaderMetricButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final Color valueColor;
  final String semanticLabel;
  final VoidCallback onTap;

  const _HeaderMetricButton({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.valueColor,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: iconColor, size: 26),
              const SizedBox(width: 6),
              Text(
                value,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: valueColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared 4-tab Bottom Navigation Bar (Belajar, Jembatan, Kamus, Profil).
class IsyaraBottomNav extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int>? onSelectTab;

  const IsyaraBottomNav({
    super.key,
    required this.activeIndex,
    this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    const items = [
      (label: 'Belajar', icon: Icons.home_rounded, route: '/'),
      (label: 'Jembatan', icon: Icons.sign_language_rounded, route: '/jembatan'),
      (label: 'Kamus', icon: Icons.menu_book_rounded, route: '/kamus'),
      (label: 'Profil', icon: Icons.person_rounded, route: '/profil'),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.outline, width: 2)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: List.generate(items.length, (i) {
            final item = items[i];
            final active = i == activeIndex;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Semantics(
                  button: true,
                  selected: active,
                  label: item.label,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: active
                        ? null
                        : () {
                            if (onSelectTab != null) {
                              onSelectTab!(i);
                            } else {
                              Navigator.pushReplacementNamed(context, item.route);
                            }
                          },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? p.primaryContainer : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: active
                            ? Border.all(color: p.primaryBright, width: 2)
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.icon,
                            size: 22,
                            color: active
                                ? p.onPrimaryContainer
                                : p.onSurfaceVariant,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: active
                                  ? p.onPrimaryContainer
                                  : p.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Friendly offline vector mascot for Isyara (replaces remote image URLs).
class IsyaraMascotAvatar extends StatelessWidget {
  final double size;

  const IsyaraMascotAvatar({super.key, this.size = 88});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.primaryContainer,
        shape: BoxShape.circle,
        border: Border.all(color: p.primaryBright, width: 3),
        boxShadow: [
          BoxShadow(
            color: p.primaryShadow,
            offset: const Offset(0, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.sign_language_rounded,
            size: size * 0.52,
            color: p.onPrimaryContainer,
          ),
          Positioned(
            bottom: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: p.bee,
                shape: BoxShape.circle,
                border: Border.all(color: p.surface, width: 2),
              ),
              child: Icon(Icons.auto_awesome, size: size * 0.16, color: p.onBee),
            ),
          ),
        ],
      ),
    );
  }
}

/// Offline animated 3D BISINDO gesture demonstration widget supporting
/// varying 3D handshapes, facial NMM brow/head cues, speed & loop controls,
/// ghost camera guide mode, and cycle-completion callbacks for multi-word sequences.
class IsyaraSignIllustration extends StatefulWidget {
  final BisindoWord word;
  final double speed;
  final bool isPlaying;
  final bool loop;
  final double? height;
  final double opacity;
  final bool isGhostGuide;
  final bool showSilhouette;
  final VoidCallback? onCycleComplete;

  const IsyaraSignIllustration({
    super.key,
    required this.word,
    this.speed = 1.0,
    this.isPlaying = true,
    this.loop = true,
    this.height = 220,
    this.opacity = 1.0,
    this.isGhostGuide = false,
    this.showSilhouette = true,
    this.onCycleComplete,
  });

  @override
  State<IsyaraSignIllustration> createState() => _IsyaraSignIllustrationState();
}

class _IsyaraSignIllustrationState extends State<IsyaraSignIllustration>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationForSpeed(widget.speed),
    );
    _controller.addStatusListener(_handleStatus);
    _syncPlayback();
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !widget.loop) {
      widget.onCycleComplete?.call();
    }
  }

  Duration _durationForSpeed(double speed) {
    final ms = (1700 / speed.clamp(0.25, 2.0)).round();
    return Duration(milliseconds: ms);
  }

  void _syncPlayback() {
    if (!widget.isPlaying) {
      _controller.stop();
      return;
    }
    if (widget.loop) {
      _controller.repeat();
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant IsyaraSignIllustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speed != widget.speed) {
      _controller.duration = _durationForSpeed(widget.speed);
    }
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.loop != widget.loop ||
        oldWidget.word.id != widget.word.id) {
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final useRiggedWebGl =
        !widget.isGhostGuide && RiggedHand3DViewer.isSupported;

    final child = useRiggedWebGl
        ? RiggedHand3DViewer(
            word: widget.word,
            speed: widget.speed,
            isPlaying: widget.isPlaying,
            loop: widget.loop,
            onCycleComplete: widget.onCycleComplete,
          )
        : AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return CustomPaint(
                painter: _SignGuidePainter(
                  word: widget.word,
                  progress: _controller.value,
                  palette: p,
                  opacity: widget.opacity,
                  isGhostGuide: widget.isGhostGuide,
                  showSilhouette: widget.showSilhouette,
                ),
              );
            },
          );

    if (widget.height == null) {
      return SizedBox.expand(child: child);
    }
    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: child,
    );
  }
}

class _SignGuidePainter extends CustomPainter {
  final BisindoWord word;
  final double progress;
  final IsyaraPalette palette;
  final double opacity;
  final bool isGhostGuide;
  final bool showSilhouette;

  _SignGuidePainter({
    required this.word,
    required this.progress,
    required this.palette,
    required this.opacity,
    required this.isGhostGuide,
    required this.showSilhouette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final choreo = BisindoChoreographies.forWord(word);

    // 1. Subtle anatomical head + shoulders + NMM facial brow cue
    if (showSilhouette) {
      final silhouettePaint = Paint()
        ..color = palette.outline.withValues(alpha: (0.55 * opacity).clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;

      final nodOffset = choreo.headNodAmp * math.sin(progress * math.pi * 2) * 5.0;
      final headCenter = Offset(size.width * 0.5, size.height * 0.24 + nodOffset);
      final headR = size.height * 0.105;
      canvas.drawCircle(headCenter, headR, silhouettePaint);

      // Draw expressive NMM eyebrows when required by the BISINDO sign
      if (word.expectedNmm == NmmMarker.question) {
        final browPaint = Paint()
          ..color = palette.beetle.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        final lBrow = Path()
          ..moveTo(headCenter.dx - headR * 0.55, headCenter.dy - headR * 0.12)
          ..quadraticBezierTo(
            headCenter.dx - headR * 0.30,
            headCenter.dy - headR * 0.42,
            headCenter.dx - headR * 0.08,
            headCenter.dy - headR * 0.16,
          );
        final rBrow = Path()
          ..moveTo(headCenter.dx + headR * 0.08, headCenter.dy - headR * 0.16)
          ..quadraticBezierTo(
            headCenter.dx + headR * 0.30,
            headCenter.dy - headR * 0.42,
            headCenter.dx + headR * 0.55,
            headCenter.dy - headR * 0.12,
          );
        canvas.drawPath(lBrow, browPaint);
        canvas.drawPath(rBrow, browPaint);
      } else if (word.expectedNmm == NmmMarker.negation) {
        final browPaint = Paint()
          ..color = palette.error.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(headCenter.dx - headR * 0.5, headCenter.dy - headR * 0.25),
          Offset(headCenter.dx - headR * 0.1, headCenter.dy - headR * 0.06),
          browPaint,
        );
        canvas.drawLine(
          Offset(headCenter.dx + headR * 0.5, headCenter.dy - headR * 0.25),
          Offset(headCenter.dx + headR * 0.1, headCenter.dy - headR * 0.06),
          browPaint,
        );
      }

      final shoulderPath = Path()
        ..moveTo(size.width * 0.22, size.height * 0.90)
        ..quadraticBezierTo(
          size.width * 0.27,
          size.height * 0.48,
          size.width * 0.50,
          size.height * 0.45,
        )
        ..quadraticBezierTo(
          size.width * 0.73,
          size.height * 0.48,
          size.width * 0.78,
          size.height * 0.90,
        );
      canvas.drawPath(shoulderPath, silhouettePaint);
    }

    // 2. Subtle motion guide arc beneath 3D hands
    final pathPts = choreo.keyframes.map((k) => k.primaryOffset).toList();
    if (pathPts.length >= 2) {
      final path = Path()
        ..moveTo(
          pathPts.first.dx * size.width,
          (pathPts.first.dy - 0.10) * size.height,
        );
      for (var i = 1; i < pathPts.length; i++) {
        path.lineTo(
          pathPts[i].dx * size.width,
          (pathPts[i].dy - 0.10) * size.height,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = (isGhostGuide ? palette.secondary : palette.primaryBright)
              .withValues(alpha: (0.24 * opacity).clamp(0.0, 0.35))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 3. Articulated 3D volumetric hand demonstration
    final hands3D = Hand3DKinematics.sampleChoreography(
      choreo,
      progress,
      scale: isGhostGuide ? 0.25 : 0.28,
    );
    Hand3DMeshPainter(
      hands: hands3D,
      opacity: opacity,
      isGhostGuide: isGhostGuide,
      palette: palette,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(covariant _SignGuidePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.word.id != word.id ||
        oldDelegate.opacity != opacity ||
        oldDelegate.isGhostGuide != isGhostGuide ||
        oldDelegate.showSilhouette != showSilhouette ||
        oldDelegate.palette.isHighContrast != palette.isHighContrast;
  }
}

/// Compact color legend + step-by-step movement card for a [BisindoWord].
class SignStepsCard extends StatelessWidget {
  final BisindoWord word;

  const SignStepsCard({super.key, required this.word});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final stepsList =
        word.steps.isNotEmpty ? word.steps : [word.description];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SignHandLegendPill(
              color: p.isHighContrast ? p.primary : const Color(0xFF58CC02),
              label: word.handsRequired >= 2
                  ? 'Tangan Kanan (Hijau)'
                  : '1 Tangan (Hijau)',
            ),
            if (word.handsRequired >= 2)
              _SignHandLegendPill(
                color: p.isHighContrast
                    ? p.secondary
                    : const Color(0xFF1CB0F6),
                label: 'Tangan Kiri (Biru)',
              ),
          ],
        ),
        const SizedBox(height: 12),
        IsyaraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'LANGKAH GERAKAN',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: p.secondary,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < stepsList.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i < stepsList.length - 1 ? 10 : 0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.primaryContainer,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.primaryBright, width: 2),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: p.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          stepsList[i],
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: p.onSurface,
                                    fontWeight: FontWeight.w700,
                                    height: 1.35,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SignHandLegendPill extends StatelessWidget {
  final Color color;
  final String label;

  const _SignHandLegendPill({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: p.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact A/B demo variant switcher (`Avatar 3D` vs `Video Manusia`).
class IsyaraAbDemoToggle extends StatelessWidget {
  final String variant;
  final ValueChanged<String> onChanged;

  const IsyaraAbDemoToggle({
    super.key,
    required this.variant,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        children: [
          for (final opt in const [
            (id: 'avatar_3d', icon: Icons.view_in_ar_rounded, label: 'Avatar 3D'),
            (id: 'human_video', icon: Icons.ondemand_video_rounded, label: 'Video Manusia'),
          ])
            Expanded(
              child: Semantics(
                button: true,
                selected: variant == opt.id,
                label: opt.label,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(opt.id);
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: variant == opt.id ? p.surface : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: variant == opt.id
                            ? Border.all(color: p.secondary, width: 2)
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            opt.icon,
                            size: 16,
                            color: variant == opt.id
                                ? p.secondary
                                : p.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              opt.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: variant == opt.id
                                    ? p.onSurface
                                    : p.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens a quick A/B tutorial sheet (3D Avatar or Real Human Video) directly during camera practice.
Future<void> showSignTutorialSheet(
  BuildContext context,
  BisindoWord word,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: IsyaraPalette.of(context).surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      final p = IsyaraPalette.of(sheetCtx);
      final appState = sheetCtx.watch<AppState>();
      final variant = appState.settings.demoVariant;

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TUTORIAL GERAKAN',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: p.secondary,
                          ),
                        ),
                        Text(
                          word.label,
                          style: Theme.of(sheetCtx).textTheme.headlineSmall,
                        ),
                      ],
                    ),
                  ),
                  IsyaraIconButton(
                    icon: Icons.close_rounded,
                    semanticLabel: 'Tutup Tutorial',
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              IsyaraAbDemoToggle(
                variant: variant,
                onChanged: (next) => appState.updateSettings(
                  appState.settings.copyWith(demoVariant: next),
                ),
              ),
              const SizedBox(height: 12),
              if (variant == 'human_video')
                HumanSignVideoPlayer(word: word, height: 220)
              else
                IsyaraSignIllustration(
                  key: ValueKey('sheet_demo_${word.id}'),
                  word: word,
                  speed: 0.9,
                  isPlaying: true,
                  loop: true,
                  height: 220,
                ),
              const SizedBox(height: 14),
              SignStepsCard(word: word),
              const SizedBox(height: 16),
              IsyaraTactileButton(
                label: 'Tutup & Lanjut Praktik',
                icon: Icons.check_rounded,
                fullWidth: true,
                onPressed: () => Navigator.pop(sheetCtx),
              ),
            ],
          ),
        ),
      );
    },
  );
}
