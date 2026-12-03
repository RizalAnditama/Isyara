enum SoundAlertCategory {
  sirenAlarm,
  vehicleHorn,
  doorbellKnock,
  voiceCall,
  music,
  ambientSafe,
}

class FeelSoundEvent {
  final SoundAlertCategory category;
  final String title;
  final String rawLabel;
  final double confidence;
  final DateTime timestamp;
  final bool shouldFlashScreen;
  final String hapticSignatureName;

  const FeelSoundEvent({
    required this.category,
    required this.title,
    required this.rawLabel,
    required this.confidence,
    required this.timestamp,
    required this.shouldFlashScreen,
    required this.hapticSignatureName,
  });
}

class MusicSpectrumFrame {
  final double subBassEnergy;
  final List<double> bandEnergies;
  final bool isBeatOnset;
  final int bpmEstimate;
  final int amplitude0to255;

  const MusicSpectrumFrame({
    required this.subBassEnergy,
    required this.bandEnergies,
    required this.isBeatOnset,
    required this.bpmEstimate,
    required this.amplitude0to255,
  });

  static const idle = MusicSpectrumFrame(
    subBassEnergy: 0.0,
    bandEnergies: [0.18, 0.35, 0.25, 0.45, 0.30, 0.40, 0.20],
    isBeatOnset: false,
    bpmEstimate: 0,
    amplitude0to255: 0,
  );
}
