import 'package:material_ui/material_ui.dart';

/// Isyara Accessible Duolingo-Inspired Design Tokens
class IsyaraColors {
  // Brand & Gamification
  static const Color featherGreen = Color(0xFF58CC02);
  static const Color onPrimaryBright = Color(0xFF132A00);
  static const Color featherGreenAccessible = Color(0xFF2E7D00);
  static const Color featherGreenDark = Color(0xFF46A302);
  static const Color maskGreen = Color(0xFF89E219);
  static const Color paleGreen = Color(0xFFD7FFB8);
  static const Color onPrimaryContainer = Color(0xFF1F5C00);

  // Accents
  static const Color macawBlue = Color(0xFF1CB0F6);
  static const Color onSecondaryBright = Color(0xFF002438);
  static const Color macawBlueAccessible = Color(0xFF0077B6);
  static const Color macawBlueDark = Color(0xFF1899D6);
  static const Color streakOrange = Color(0xFFFF9600);
  static const Color onStreak = Color(0xFF2B1800);
  static const Color beeYellow = Color(0xFFFFC800);
  static const Color onBee = Color(0xFF2D2300);
  static const Color beetlePurple = Color(0xFFCE82FF);
  static const Color onBeetle = Color(0xFF2B0047);

  // Semantic
  static const Color cardinalRed = Color(0xFFFF4B4B);
  static const Color cardinalRedAccessible = Color(0xFFC81E1E);
  static const Color cardinalRedDark = Color(0xFFEA2B2B);
  static const Color paleRed = Color(0xFFFFDFE0);
  static const Color onErrorContainer = Color(0xFF8A0F0F);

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
  static const Color hcPrimaryDark = Color(0xFF00B248);
  static const Color hcSecondary = Color(0xFF38BDF8);
  static const Color hcSecondaryDark = Color(0xFF0284C7);
  static const Color hcError = Color(0xFFFF6B6B);
  static const Color hcErrorDark = Color(0xFFD93838);
  static const Color hcBorder = Color(0xFFFFFFFF);
  static const Color hcTextVariant = Color(0xFFE5E5E5);
  static const Color hcDisabled = Color(0xFF7A8699);
}

@immutable
class IsyaraPalette extends ThemeExtension<IsyaraPalette> {
  final bool isHighContrast;
  final Color surface;
  final Color surfaceContainer;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outline;
  final Color disabled;
  final Color primary;
  final Color onPrimary;
  final Color primaryBright;
  final Color onPrimaryBright;
  final Color primaryShadow;
  final Color primaryHighlight;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryShadow;
  final Color error;
  final Color onError;
  final Color errorShadow;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color streak;
  final Color onStreak;
  final Color bee;
  final Color onBee;
  final Color beetle;
  final Color onBeetle;

  const IsyaraPalette({
    required this.isHighContrast,
    required this.surface,
    required this.surfaceContainer,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.disabled,
    required this.primary,
    required this.onPrimary,
    required this.primaryBright,
    required this.onPrimaryBright,
    required this.primaryShadow,
    required this.primaryHighlight,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryShadow,
    required this.error,
    required this.onError,
    required this.errorShadow,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.streak,
    required this.onStreak,
    required this.bee,
    required this.onBee,
    required this.beetle,
    required this.onBeetle,
  });

  static const light = IsyaraPalette(
    isHighContrast: false,
    surface: IsyaraColors.snowWhite,
    surfaceContainer: IsyaraColors.polarGray,
    onSurface: IsyaraColors.eelBlack,
    onSurfaceVariant: IsyaraColors.wolfGray,
    outline: IsyaraColors.swanGray,
    disabled: IsyaraColors.hareGray,
    primary: IsyaraColors.featherGreenAccessible,
    onPrimary: Colors.white,
    primaryBright: IsyaraColors.featherGreen,
    onPrimaryBright: IsyaraColors.onPrimaryBright,
    primaryShadow: IsyaraColors.featherGreenDark,
    primaryHighlight: IsyaraColors.maskGreen,
    primaryContainer: IsyaraColors.paleGreen,
    onPrimaryContainer: IsyaraColors.onPrimaryContainer,
    secondary: IsyaraColors.macawBlueAccessible,
    onSecondary: Colors.white,
    secondaryShadow: IsyaraColors.macawBlueDark,
    error: IsyaraColors.cardinalRedAccessible,
    onError: Colors.white,
    errorShadow: IsyaraColors.cardinalRedDark,
    errorContainer: IsyaraColors.paleRed,
    onErrorContainer: IsyaraColors.onErrorContainer,
    streak: IsyaraColors.streakOrange,
    onStreak: IsyaraColors.onStreak,
    bee: IsyaraColors.beeYellow,
    onBee: IsyaraColors.onBee,
    beetle: IsyaraColors.beetlePurple,
    onBeetle: IsyaraColors.onBeetle,
  );

  static const highContrast = IsyaraPalette(
    isHighContrast: true,
    surface: IsyaraColors.hcBackground,
    surfaceContainer: IsyaraColors.hcSurface,
    onSurface: Colors.white,
    onSurfaceVariant: IsyaraColors.hcTextVariant,
    outline: IsyaraColors.hcBorder,
    disabled: IsyaraColors.hcDisabled,
    primary: IsyaraColors.hcPrimary,
    onPrimary: Colors.black,
    primaryBright: IsyaraColors.hcPrimary,
    onPrimaryBright: Colors.black,
    primaryShadow: IsyaraColors.hcPrimaryDark,
    primaryHighlight: IsyaraColors.maskGreen,
    primaryContainer: Color(0xFF0A331C),
    onPrimaryContainer: IsyaraColors.hcPrimary,
    secondary: IsyaraColors.hcSecondary,
    onSecondary: Colors.black,
    secondaryShadow: IsyaraColors.hcSecondaryDark,
    error: IsyaraColors.hcError,
    onError: Colors.black,
    errorShadow: IsyaraColors.hcErrorDark,
    errorContainer: Color(0xFF3A1215),
    onErrorContainer: IsyaraColors.hcError,
    streak: IsyaraColors.streakOrange,
    onStreak: Colors.black,
    bee: IsyaraColors.beeYellow,
    onBee: Colors.black,
    beetle: IsyaraColors.beetlePurple,
    onBeetle: Colors.black,
  );

  static IsyaraPalette of(BuildContext context) {
    return Theme.of(context).extension<IsyaraPalette>() ?? light;
  }

  @override
  IsyaraPalette copyWith({bool? isHighContrast}) {
    return this;
  }

  @override
  IsyaraPalette lerp(ThemeExtension<IsyaraPalette>? other, double t) {
    if (other is! IsyaraPalette) return this;
    return t < 0.5 ? this : other;
  }
}

class IsyaraTheme {
  static TextTheme _buildTextTheme(Color primaryText, Color secondaryText) {
    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'Fredoka',
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
      headlineSmall: TextStyle(
        fontFamily: 'Fredoka',
        fontSize: 22,
        height: 1.25,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w800,
        color: primaryText,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 17,
        height: 1.45,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 15,
        height: 1.45,
        fontWeight: FontWeight.w600,
        color: secondaryText,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 15,
        height: 1.15,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w800,
        color: primaryText,
      ),
      labelSmall: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
    );
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: IsyaraColors.snowWhite,
      colorScheme: const ColorScheme.light(
        primary: IsyaraColors.featherGreenAccessible,
        onPrimary: Colors.white,
        secondary: IsyaraColors.macawBlueAccessible,
        onSecondary: Colors.white,
        error: IsyaraColors.cardinalRedAccessible,
        onError: Colors.white,
        surface: IsyaraColors.snowWhite,
        onSurface: IsyaraColors.eelBlack,
      ),
      fontFamily: 'Nunito',
      textTheme: _buildTextTheme(
        IsyaraColors.eelBlack,
        IsyaraColors.wolfGray,
      ),
      extensions: const [IsyaraPalette.light],
    );
  }

  static ThemeData highContrast() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: IsyaraColors.hcBackground,
      colorScheme: const ColorScheme.dark(
        primary: IsyaraColors.hcPrimary,
        onPrimary: Colors.black,
        secondary: IsyaraColors.hcSecondary,
        onSecondary: Colors.black,
        error: IsyaraColors.hcError,
        onError: Colors.black,
        surface: IsyaraColors.hcSurface,
        onSurface: Colors.white,
      ),
      fontFamily: 'Nunito',
      textTheme: _buildTextTheme(
        Colors.white,
        IsyaraColors.hcTextVariant,
      ),
      extensions: const [IsyaraPalette.highContrast],
    );
  }
}
