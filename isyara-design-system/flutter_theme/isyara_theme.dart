import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// IsyaraAI Accessible Duolingo-Inspired Design Tokens
class IsyaraColors {
  // Brand & Gamification
  static const Color featherGreen = Color(0xFF58CC02);
  static const Color featherGreenAccessible = Color(0xFF2E7D00);
  static const Color featherGreenDark = Color(0xFF46A302);
  static const Color maskGreen = Color(0xFF89E219);
  static const Color paleGreen = Color(0xFFD7FFB8);

  // Accents
  static const Color macawBlue = Color(0xFF1CB0F6);
  static const Color macawBlueAccessible = Color(0xFF0077B6);
  static const Color macawBlueDark = Color(0xFF1899D6);
  static const Color streakOrange = Color(0xFFFF9600);
  static const Color beeYellow = Color(0xFFFFC800);
  static const Color beetlePurple = Color(0xFFCE82FF);

  // Semantic
  static const Color cardinalRed = Color(0xFFFF4B4B);
  static const Color cardinalRedAccessible = Color(0xFFC81E1E);
  static const Color cardinalRedDark = Color(0xFFEA2B2B);
  static const Color paleRed = Color(0xFFFFDFE0);

  // Neutrals
  static const Color snowWhite = Color(0xFFFFFFFF);
  static const Color polarGray = Color(0xFFF7F7F7);
  static const Color swanGray = Color(0xFFE5E5E5);
  static const Color hareGray = Color(0xFFAFAFAF);
  static const Color wolfGray = Color(0xFF595959);
  static const Color eelBlack = Color(0xFF3C3C3C);

  // High Contrast Mode
  static const Color hcBackground = Color(0xFF0B0F14);
  static const Color hcSurface = Color(0xFF151C24);
  static const Color hcPrimary = Color(0xFF00E676);
  static const Color hcSecondary = Color(0xFF38BDF8);
  static const Color hcError = Color(0xFFFF6B6B);
}

class IsyaraTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: IsyaraColors.snowWhite,
      colorScheme: const ColorScheme.light(
        primary: IsyaraColors.featherGreenAccessible,
        secondary: IsyaraColors.macawBlueAccessible,
        error: IsyaraColors.cardinalRedAccessible,
        surface: IsyaraColors.snowWhite,
        onSurface: IsyaraColors.eelBlack,
      ),
      fontFamily: 'Nunito',
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontFamily: 'Fredoka',
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: IsyaraColors.eelBlack,
        ),
        headlineSmall: TextStyle(
          fontFamily: 'Fredoka',
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: IsyaraColors.eelBlack,
        ),
        titleMedium: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: IsyaraColors.eelBlack,
        ),
        bodyLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 1.45,
          color: IsyaraColors.eelBlack,
        ),
        bodyMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.45,
          color: IsyaraColors.wolfGray,
        ),
      ),
    );
  }

  static ThemeData highContrast() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: IsyaraColors.hcBackground,
      colorScheme: const ColorScheme.dark(
        primary: IsyaraColors.hcPrimary,
        secondary: IsyaraColors.hcSecondary,
        error: IsyaraColors.hcError,
        surface: IsyaraColors.hcSurface,
        onSurface: Colors.white,
      ),
      fontFamily: 'Nunito',
    );
  }
}

/// Signature Duolingo-style 3D tactile pressable button with haptic feedback
class IsyaraTactileButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color shadowColor;
  final Color textColor;
  final IconData? icon;

  const IsyaraTactileButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.backgroundColor = IsyaraColors.featherGreenAccessible,
    this.shadowColor = IsyaraColors.featherGreenDark,
    this.textColor = Colors.white,
    this.icon,
  });

  @override
  State<IsyaraTactileButton> createState() => _IsyaraTactileButtonState();
}

class _IsyaraTactileButtonState extends State<IsyaraTactileButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null;
    final Color bg = enabled ? widget.backgroundColor : IsyaraColors.swanGray;
    final Color shd = enabled ? widget.shadowColor : IsyaraColors.hareGray;
    final Color fg = enabled ? widget.textColor : IsyaraColors.wolfGray;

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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        transform: Matrix4.translationValues(0, _isPressed ? 4 : 0, 0),
        constraints: const BoxConstraints(minHeight: 52, minWidth: 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: _isPressed
              ? []
              : [BoxShadow(color: shd, offset: const Offset(0, 4), blurRadius: 0)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.icon != null) ...[
              Icon(widget.icon, color: fg, size: 20),
              const SizedBox(width: 8),
            ],
            Text(
              widget.label.toUpperCase(),
              style: TextStyle(
                color: fg,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
