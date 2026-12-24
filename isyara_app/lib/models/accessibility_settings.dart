import 'dart:ui';

class AccessibilitySettings {
  static const List<String> supportedAppLocales = [
    'id-ID',
    'en-US',
    'ms-MY',
    'fil-PH',
    'th-TH',
    'vi-VN',
    'km-KH',
    'my-MM',
  ];

  final bool highContrast;
  final String themeMode; // 'system' | 'light' | 'dark'
  final double textScale;
  final bool adaptivePace;
  final bool hapticEnabled;
  final bool pocketBoostEnabled;
  final bool skeletonOverlay;
  final bool conductiveEqEnabled;
  final bool cameraCalibrated;
  final bool swapHandedness;
  final String demoVariant; // 'avatar_3d' | 'human_video'
  final String appLocaleCode; // BCP-47 App Locale (independent from Sign System)
  final String signSystemId; // 'bisindo' | 'asl' | 'bim' | downloaded pack id

  const AccessibilitySettings({
    this.highContrast = false,
    this.themeMode = 'system',
    this.textScale = 1.0,
    this.adaptivePace = true,
    this.hapticEnabled = true,
    this.pocketBoostEnabled = false,
    this.skeletonOverlay = true,
    this.conductiveEqEnabled = false,
    this.cameraCalibrated = false,
    this.swapHandedness = false,
    this.demoVariant = 'avatar_3d',
    this.appLocaleCode = 'id-ID',
    this.signSystemId = 'bisindo',
  });

  Locale get flutterLocale {
    final parts = appLocaleCode.split('-');
    if (parts.length >= 2) {
      return Locale(parts[0], parts[1]);
    }
    return Locale(parts.first);
  }

  String get shortLanguageCode => appLocaleCode.split('-').first.toLowerCase();

  bool get needsTallLineHeight =>
      const {'th', 'km', 'my'}.contains(shortLanguageCode);

  AccessibilitySettings copyWith({
    bool? highContrast,
    String? themeMode,
    double? textScale,
    bool? adaptivePace,
    bool? hapticEnabled,
    bool? pocketBoostEnabled,
    bool? skeletonOverlay,
    bool? conductiveEqEnabled,
    bool? cameraCalibrated,
    bool? swapHandedness,
    String? demoVariant,
    String? appLocaleCode,
    String? signSystemId,
  }) {
    return AccessibilitySettings(
      highContrast: highContrast ?? this.highContrast,
      themeMode: themeMode ?? this.themeMode,
      textScale: textScale ?? this.textScale,
      adaptivePace: adaptivePace ?? this.adaptivePace,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      pocketBoostEnabled: pocketBoostEnabled ?? this.pocketBoostEnabled,
      skeletonOverlay: skeletonOverlay ?? this.skeletonOverlay,
      conductiveEqEnabled: conductiveEqEnabled ?? this.conductiveEqEnabled,
      cameraCalibrated: cameraCalibrated ?? this.cameraCalibrated,
      swapHandedness: swapHandedness ?? this.swapHandedness,
      demoVariant: demoVariant ?? this.demoVariant,
      appLocaleCode: appLocaleCode ?? this.appLocaleCode,
      signSystemId: signSystemId ?? this.signSystemId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'highContrast': highContrast,
      'themeMode': themeMode,
      'textScale': textScale,
      'adaptivePace': adaptivePace,
      'hapticEnabled': hapticEnabled,
      'pocketBoostEnabled': pocketBoostEnabled,
      'skeletonOverlay': skeletonOverlay,
      'conductiveEqEnabled': conductiveEqEnabled,
      'cameraCalibrated': cameraCalibrated,
      'swapHandedness': swapHandedness,
      'demoVariant': demoVariant,
      'appLocaleCode': appLocaleCode,
      'signSystemId': signSystemId,
    };
  }

  factory AccessibilitySettings.fromMap(Map<String, dynamic> map) {
    final rawTheme = (map['themeMode'] as String? ?? 'system').trim();
    final rawDemo = (map['demoVariant'] as String? ?? 'avatar_3d').trim();
    final rawLocale = (map['appLocaleCode'] as String? ?? 'id-ID').trim();
    final rawSign =
        (map['signSystemId'] as String? ?? 'bisindo').trim().toLowerCase();
    return AccessibilitySettings(
      highContrast: map['highContrast'] as bool? ?? false,
      themeMode: const {'system', 'light', 'dark'}.contains(rawTheme)
          ? rawTheme
          : 'system',
      textScale: (map['textScale'] as num?)?.toDouble() ?? 1.0,
      adaptivePace: map['adaptivePace'] as bool? ?? true,
      hapticEnabled: map['hapticEnabled'] as bool? ?? true,
      pocketBoostEnabled: map['pocketBoostEnabled'] as bool? ?? false,
      skeletonOverlay: map['skeletonOverlay'] as bool? ?? true,
      conductiveEqEnabled: map['conductiveEqEnabled'] as bool? ?? false,
      cameraCalibrated: map['cameraCalibrated'] as bool? ?? false,
      swapHandedness: map['swapHandedness'] as bool? ?? false,
      demoVariant: const {'avatar_3d', 'human_video'}.contains(rawDemo)
          ? rawDemo
          : 'avatar_3d',
      appLocaleCode: supportedAppLocales.contains(rawLocale)
          ? rawLocale
          : 'id-ID',
      signSystemId: rawSign.isNotEmpty ? rawSign : 'bisindo',
    );
  }
}
