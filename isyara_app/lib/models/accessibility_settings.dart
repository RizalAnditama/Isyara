class AccessibilitySettings {
  final bool highContrast;
  final double textScale;
  final bool adaptivePace;
  final bool hapticEnabled;
  final bool skeletonOverlay;
  final bool conductiveEqEnabled;

  const AccessibilitySettings({
    this.highContrast = false,
    this.textScale = 1.0,
    this.adaptivePace = true,
    this.hapticEnabled = true,
    this.skeletonOverlay = true,
    this.conductiveEqEnabled = false,
  });

  AccessibilitySettings copyWith({
    bool? highContrast,
    double? textScale,
    bool? adaptivePace,
    bool? hapticEnabled,
    bool? skeletonOverlay,
    bool? conductiveEqEnabled,
  }) {
    return AccessibilitySettings(
      highContrast: highContrast ?? this.highContrast,
      textScale: textScale ?? this.textScale,
      adaptivePace: adaptivePace ?? this.adaptivePace,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      skeletonOverlay: skeletonOverlay ?? this.skeletonOverlay,
      conductiveEqEnabled: conductiveEqEnabled ?? this.conductiveEqEnabled,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'highContrast': highContrast,
      'textScale': textScale,
      'adaptivePace': adaptivePace,
      'hapticEnabled': hapticEnabled,
      'skeletonOverlay': skeletonOverlay,
      'conductiveEqEnabled': conductiveEqEnabled,
    };
  }

  factory AccessibilitySettings.fromMap(Map<String, dynamic> map) {
    return AccessibilitySettings(
      highContrast: map['highContrast'] as bool? ?? false,
      textScale: (map['textScale'] as num?)?.toDouble() ?? 1.0,
      adaptivePace: map['adaptivePace'] as bool? ?? true,
      hapticEnabled: map['hapticEnabled'] as bool? ?? true,
      skeletonOverlay: map['skeletonOverlay'] as bool? ?? true,
      conductiveEqEnabled: map['conductiveEqEnabled'] as bool? ?? false,
    );
  }
}
