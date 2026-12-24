// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Isyara';

  @override
  String get backButtonLabel => 'Back';

  @override
  String get accessibilitySettingsTitle => 'Accessibility & Language';

  @override
  String get quickCountryPresetsTitle => 'Quick Country Presets';

  @override
  String get appLocaleLabel => 'App Locale (UI & Speech)';

  @override
  String get signSystemLabel => 'Sign System';

  @override
  String get pocketBoostTitle => 'Pocket Boost Haptics';

  @override
  String get pocketBoostSubtitle =>
      'Stronger 350-500 ms bursts when your phone is in a pocket';

  @override
  String get themeModeTitle => 'Display Theme';

  @override
  String get talkTableTitle => 'Talk Table 180';

  @override
  String get talkQuickWaitLabel => 'One Moment';

  @override
  String get talkQuickWaitMsg => 'Please wait a moment.';

  @override
  String get talkQuickSitLabel => 'Please Sit';

  @override
  String get talkQuickSitMsg => 'Please have a seat.';

  @override
  String get talkQuickSlowLabel => 'Speak Slowly';

  @override
  String get talkQuickSlowMsg => 'Please speak more slowly.';

  @override
  String get talkQuickRepeatLabel => 'Repeat';

  @override
  String get talkQuickRepeatMsg => 'Please repeat that once more.';

  @override
  String get clearSessionLabel => 'Clear Session';

  @override
  String get bridgeQuickHello => 'Hello';

  @override
  String get bridgeQuickThankYou => 'Thank You';

  @override
  String get bridgeQuickHelp => 'Help';

  @override
  String get offlineVoiceUnavailable =>
      'Offline voice unavailable for this locale (visual text active)';

  @override
  String get offlineSttUnavailable =>
      'Offline speech pack unavailable; type or switch App Locale';

  @override
  String get videoClipFallbackTitle =>
      'Human sign clip not bundled for this sign yet';

  @override
  String get use3dAvatarCta => 'Use 3D Avatar';

  @override
  String get dialectDictTitle => 'Personal Dialect Dictionary';

  @override
  String get exportJsonLabel => 'Export JSON';

  @override
  String get importJsonLabel => 'Import JSON';

  @override
  String get leaderboardTitle => 'Leaderboard';

  @override
  String get filterGlobalLabel => 'Global';

  @override
  String get filterSignSystemLabel => 'Sign System';

  @override
  String get filterCohortLabel => 'Cohort';

  @override
  String get pack3dOnlyNotice => '3D Avatar demonstration active for this pack';
}
