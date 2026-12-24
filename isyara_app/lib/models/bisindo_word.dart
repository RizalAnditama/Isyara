import 'dart:ui';

import 'recognition_models.dart';

enum WordCategory { sapaan, keluarga, layanan, umum }

typedef BisindoWord = SignWord;

class SignWord {
  final String conceptId;
  final String signSystemId;
  final String label;
  final String gloss;
  final String unitId;
  final WordCategory category;
  final int handsRequired;
  final String description;
  final String coachingTip;
  final String iconKey;
  final int xpReward;
  final List<Offset> trajectoryPoints;
  final List<Offset> secondaryTrajectoryPoints;
  final NmmMarker expectedNmm;
  final List<String> steps;
  final bool curvedTrajectory;
  final bool allowHoldGesture;
  final bool isForwardPush;
  final String? localVideoAsset;
  final Map<String, String> localizedLabels;

  const SignWord({
    String? conceptId,
    String? id,
    this.signSystemId = 'bisindo',
    required this.label,
    required this.gloss,
    required this.unitId,
    required this.category,
    required this.handsRequired,
    required this.description,
    required this.coachingTip,
    required this.iconKey,
    this.xpReward = 15,
    required this.trajectoryPoints,
    this.secondaryTrajectoryPoints = const [],
    this.expectedNmm = NmmMarker.neutral,
    this.steps = const [],
    this.curvedTrajectory = true,
    this.allowHoldGesture = false,
    this.isForwardPush = false,
    this.localVideoAsset,
    this.localizedLabels = const {},
  }) : conceptId = conceptId ?? id ?? '';

  String get id => conceptId;

  String labelForLocale(String appLocaleCode) {
    final lang = appLocaleCode.split('-').first.toLowerCase();
    return localizedLabels[lang] ?? label;
  }

  String get handsLabel => handsRequired == 1 ? '1 Tangan' : '2 Tangan';
}

class LearningUnit {
  final String id;
  final int number;
  final String title;
  final String subtitle;
  final List<SignWord> words;
  final RoleplayScenario bossScenario;

  const LearningUnit({
    required this.id,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.words,
    required this.bossScenario,
  });
}

class RoleplayStep {
  final String npcPrompt;
  final String expectedWordId;
  final NmmMarker expectedNmm;
  final String hint;

  const RoleplayStep({
    required this.npcPrompt,
    required this.expectedWordId,
    this.expectedNmm = NmmMarker.neutral,
    required this.hint,
  });
}

class RoleplayScenario {
  final String id;
  final String title;
  final String npcRole;
  final String locationTag;
  final String iconKey;
  final int xpReward;
  final List<RoleplayStep> steps;

  const RoleplayScenario({
    required this.id,
    required this.title,
    required this.npcRole,
    required this.locationTag,
    required this.iconKey,
    this.xpReward = 40,
    required this.steps,
  });
}
