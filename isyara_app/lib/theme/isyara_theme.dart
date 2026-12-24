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

  // Night / Dark Mode
  static const Color darkBackground = Color(0xFF131F24);
  static const Color darkSurface = Color(0xFF1B2B33);
  static const Color darkBorder = Color(0xFF37464F);
  static const Color darkTextVariant = Color(0xFF9FB2BE);
  static const Color darkDisabled = Color(0xFF5E717D);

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
  final bool isDark;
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
    this.isDark = false,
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
    isDark: false,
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

  static const dark = IsyaraPalette(
    isHighContrast: false,
    isDark: true,
    surface: IsyaraColors.darkBackground,
    surfaceContainer: IsyaraColors.darkSurface,
    onSurface: Color(0xFFF1F7FB),
    onSurfaceVariant: IsyaraColors.darkTextVariant,
    outline: IsyaraColors.darkBorder,
    disabled: IsyaraColors.darkDisabled,
    primary: Color(0xFF58CC02),
    onPrimary: Color(0xFF0A2200),
    primaryBright: Color(0xFF6FE018),
    onPrimaryBright: Color(0xFF0A2200),
    primaryShadow: Color(0xFF3B8D00),
    primaryHighlight: Color(0xFF89E219),
    primaryContainer: Color(0xFF193610),
    onPrimaryContainer: Color(0xFF98F54A),
    secondary: Color(0xFF49C0F8),
    onSecondary: Color(0xFF002033),
    secondaryShadow: Color(0xFF1589C7),
    error: Color(0xFFFF5A5F),
    onError: Color(0xFF2B0004),
    errorShadow: Color(0xFFC4282E),
    errorContainer: Color(0xFF3B1519),
    onErrorContainer: Color(0xFFFFB3B6),
    streak: IsyaraColors.streakOrange,
    onStreak: Color(0xFF2B1800),
    bee: IsyaraColors.beeYellow,
    onBee: Color(0xFF2D2300),
    beetle: IsyaraColors.beetlePurple,
    onBeetle: Color(0xFF2B0047),
  );

  static const highContrast = IsyaraPalette(
    isHighContrast: true,
    isDark: true,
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
  static const List<String> _displayFallback = ['Nunito'];
  static const List<String> _bodyFallback = ['Nunito'];

  static TextTheme _buildTextTheme(
    Color primaryText,
    Color secondaryText, {
    bool tallScript = false,
  }) {
    final displayHeight = tallScript ? 1.38 : 1.2;
    final headlineHeight = tallScript ? 1.40 : 1.25;
    final bodyHeight = tallScript ? 1.55 : 1.45;
    final labelHeight = tallScript ? 1.38 : 1.15;

    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'Fredoka',
        fontFamilyFallback: _displayFallback,
        fontSize: 28,
        height: displayHeight,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
      headlineSmall: TextStyle(
        fontFamily: 'Fredoka',
        fontFamilyFallback: _displayFallback,
        fontSize: 22,
        height: headlineHeight,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Nunito',
        fontFamilyFallback: _bodyFallback,
        fontSize: 18,
        height: tallScript ? 1.45 : 1.3,
        fontWeight: FontWeight.w800,
        color: primaryText,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Nunito',
        fontFamilyFallback: _bodyFallback,
        fontSize: 17,
        height: bodyHeight,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Nunito',
        fontFamilyFallback: _bodyFallback,
        fontSize: 15,
        height: bodyHeight,
        fontWeight: FontWeight.w600,
        color: secondaryText,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Nunito',
        fontFamilyFallback: _bodyFallback,
        fontSize: 15,
        height: labelHeight,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w800,
        color: primaryText,
      ),
      labelSmall: TextStyle(
        fontFamily: 'Nunito',
        fontFamilyFallback: _bodyFallback,
        fontSize: 13,
        height: tallScript ? 1.45 : 1.35,
        fontWeight: FontWeight.w700,
        color: primaryText,
      ),
    );
  }

  static ThemeData light({bool tallScript = false}) {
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
      fontFamilyFallback: _bodyFallback,
      textTheme: _buildTextTheme(
        IsyaraColors.eelBlack,
        IsyaraColors.wolfGray,
        tallScript: tallScript,
      ),
      extensions: const [IsyaraPalette.light],
    );
  }

  static ThemeData dark({bool tallScript = false}) {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: IsyaraColors.darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF58CC02),
        onPrimary: Color(0xFF0A2200),
        secondary: Color(0xFF49C0F8),
        onSecondary: Color(0xFF002033),
        error: Color(0xFFFF5A5F),
        onError: Color(0xFF2B0004),
        surface: IsyaraColors.darkBackground,
        onSurface: Color(0xFFF1F7FB),
      ),
      fontFamily: 'Nunito',
      fontFamilyFallback: _bodyFallback,
      textTheme: _buildTextTheme(
        const Color(0xFFF1F7FB),
        IsyaraColors.darkTextVariant,
        tallScript: tallScript,
      ),
      extensions: const [IsyaraPalette.dark],
    );
  }

  static ThemeData highContrast({bool tallScript = false}) {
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
      fontFamilyFallback: _bodyFallback,
      textTheme: _buildTextTheme(
        Colors.white,
        IsyaraColors.hcTextVariant,
        tallScript: tallScript,
      ),
      extensions: const [IsyaraPalette.highContrast],
    );
  }
}
