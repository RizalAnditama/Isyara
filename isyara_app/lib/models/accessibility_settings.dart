class AccessibilitySettings {
  final bool highContrast;
  final String themeMode; // 'system' | 'light' | 'dark'
  final double textScale;
  final bool adaptivePace;
  final bool hapticEnabled;
  final bool skeletonOverlay;
  final bool conductiveEqEnabled;
  final bool cameraCalibrated;
  final bool swapHandedness;
  final String demoVariant; // 'avatar_3d' | 'human_video'

  const AccessibilitySettings({
    this.highContrast = false,
    this.themeMode = 'system',
    this.textScale = 1.0,
    this.adaptivePace = true,
    this.hapticEnabled = true,
    this.skeletonOverlay = true,
    this.conductiveEqEnabled = false,
    this.cameraCalibrated = false,
    this.swapHandedness = false,
    this.demoVariant = 'avatar_3d',
  });

  AccessibilitySettings copyWith({
    bool? highContrast,
    String? themeMode,
    double? textScale,
    bool? adaptivePace,
    bool? hapticEnabled,
    bool? skeletonOverlay,
    bool? conductiveEqEnabled,
    bool? cameraCalibrated,
    bool? swapHandedness,
    String? demoVariant,
  }) {
    return AccessibilitySettings(
      highContrast: highContrast ?? this.highContrast,
      themeMode: themeMode ?? this.themeMode,
      textScale: textScale ?? this.textScale,
      adaptivePace: adaptivePace ?? this.adaptivePace,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      skeletonOverlay: skeletonOverlay ?? this.skeletonOverlay,
      conductiveEqEnabled: conductiveEqEnabled ?? this.conductiveEqEnabled,
      cameraCalibrated: cameraCalibrated ?? this.cameraCalibrated,
      swapHandedness: swapHandedness ?? this.swapHandedness,
      demoVariant: demoVariant ?? this.demoVariant,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'highContrast': highContrast,
      'themeMode': themeMode,
      'textScale': textScale,
      'adaptivePace': adaptivePace,
      'hapticEnabled': hapticEnabled,
      'skeletonOverlay': skeletonOverlay,
      'conductiveEqEnabled': conductiveEqEnabled,
      'cameraCalibrated': cameraCalibrated,
      'swapHandedness': swapHandedness,
      'demoVariant': demoVariant,
    };
  }

  factory AccessibilitySettings.fromMap(Map<String, dynamic> map) {
    final rawTheme = (map['themeMode'] as String? ?? 'system').trim();
    final rawDemo = (map['demoVariant'] as String? ?? 'avatar_3d').trim();
    return AccessibilitySettings(
      highContrast: map['highContrast'] as bool? ?? false,
      themeMode: const {'system', 'light', 'dark'}.contains(rawTheme)
          ? rawTheme
          : 'system',
      textScale: (map['textScale'] as num?)?.toDouble() ?? 1.0,
      adaptivePace: map['adaptivePace'] as bool? ?? true,
      hapticEnabled: map['hapticEnabled'] as bool? ?? true,
      skeletonOverlay: map['skeletonOverlay'] as bool? ?? true,
      conductiveEqEnabled: map['conductiveEqEnabled'] as bool? ?? false,
      cameraCalibrated: map['cameraCalibrated'] as bool? ?? false,
      swapHandedness: map['swapHandedness'] as bool? ?? false,
      demoVariant: const {'avatar_3d', 'human_video'}.contains(rawDemo)
          ? rawDemo
          : 'avatar_3d',
    );
  }
}
