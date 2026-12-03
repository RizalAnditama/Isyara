import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_word.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';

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

/// Shared Gamified Top Bar: BISINDO pill, Streak pill, XP pill, Accessibility shortcut.
class IsyaraGamifiedHeader extends StatelessWidget {
  const IsyaraGamifiedHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.outline, width: 2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _StatusPill(
                    icon: Icons.sign_language_rounded,
                    iconColor: p.secondary,
                    label: 'BISINDO',
                    backgroundColor: p.surfaceContainer,
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(
                    icon: Icons.local_fire_department_rounded,
                    iconColor: p.streak,
                    label: '${appState.streak}',
                    semanticLabel: 'Streak ${appState.streak} hari',
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(
                    icon: Icons.bolt_rounded,
                    iconColor: p.bee,
                    label: '${appState.xp}',
                    semanticLabel: '${appState.xp} XP',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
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

class _StatusPill extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color? backgroundColor;
  final String? semanticLabel;

  const _StatusPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.backgroundColor,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      label: semanticLabel ?? label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: backgroundColor ?? p.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.outline, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 4),
            Text(
              label,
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
    );
  }
}

/// Shared 4-tab Bottom Navigation Bar (Belajar, Jembatan, Kamus, Profil).
class IsyaraBottomNav extends StatelessWidget {
  final int activeIndex;

  const IsyaraBottomNav({super.key, required this.activeIndex});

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
                            Navigator.pushReplacementNamed(context, item.route);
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

/// On-device Privacy Badge shown on camera/audio viewports.
class IsyaraPrivacyBadge extends StatelessWidget {
  final String text;

  const IsyaraPrivacyBadge({
    super.key,
    this.text = 'On-Device AI • Video Tidak Disimpan',
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 14, color: p.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: p.onSurface,
              ),
            ),
          ),
        ],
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

/// Offline animated BISINDO gesture demonstration widget supporting 0.5x / 0.75x / 1.0x speed & loop.
class IsyaraSignIllustration extends StatefulWidget {
  final BisindoWord word;
  final double speed;
  final bool isPlaying;
  final bool loop;
  final double height;

  const IsyaraSignIllustration({
    super.key,
    required this.word,
    this.speed = 1.0,
    this.isPlaying = true,
    this.loop = true,
    this.height = 220,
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
    _syncPlayback();
  }

  Duration _durationForSpeed(double speed) {
    final ms = (1800 / speed.clamp(0.25, 2.0)).round();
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
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _SignGuidePainter(
              word: widget.word,
              progress: _controller.value,
              palette: p,
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Container(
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
                    'GLOSS: ${widget.word.gloss}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: p.secondary,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SignGuidePainter extends CustomPainter {
  final BisindoWord word;
  final double progress;
  final IsyaraPalette palette;

  _SignGuidePainter({
    required this.word,
    required this.progress,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw subtle body silhouette (head + shoulders) for spatial sign reference
    final silhouettePaint = Paint()
      ..color = palette.outline.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    final headCenter = Offset(size.width * 0.5, size.height * 0.25);
    canvas.drawCircle(headCenter, size.height * 0.11, silhouettePaint);

    final shoulderPath = Path()
      ..moveTo(size.width * 0.24, size.height * 0.88)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.48,
        size.width * 0.50,
        size.height * 0.46,
      )
      ..quadraticBezierTo(
        size.width * 0.72,
        size.height * 0.48,
        size.width * 0.76,
        size.height * 0.88,
      );
    canvas.drawPath(shoulderPath, silhouettePaint);

    // Draw trajectory ribbon
    final pts = word.trajectoryPoints;
    if (pts.length >= 2) {
      final path = Path()
        ..moveTo(pts.first.dx * size.width, pts.first.dy * size.height);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx * size.width, pts[i].dy * size.height);
      }

      final trackPaint = Paint()
        ..color = palette.secondary.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, trackPaint);

      final accentPaint = Paint()
        ..color = palette.primaryBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(path, accentPaint);

      // Animated hand marker along trajectory
      final seg = progress * (pts.length - 1);
      final idx = seg.floor().clamp(0, pts.length - 2);
      final frac = seg - idx;
      final a = pts[idx];
      final b = pts[math.min(idx + 1, pts.length - 1)];
      final hx = (a.dx + (b.dx - a.dx) * frac) * size.width;
      final hy = (a.dy + (b.dy - a.dy) * frac) * size.height;

      canvas.drawCircle(
        Offset(hx, hy),
        18,
        Paint()..color = palette.primaryContainer,
      );
      canvas.drawCircle(
        Offset(hx, hy),
        18,
        Paint()
          ..color = palette.primaryBright
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      canvas.drawCircle(
        Offset(hx, hy),
        7,
        Paint()..color = palette.primary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SignGuidePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.word.id != word.id;
  }
}
