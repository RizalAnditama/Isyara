import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fil.dart';
import 'app_localizations_id.dart';
import 'app_localizations_km.dart';
import 'app_localizations_ms.dart';
import 'app_localizations_my.dart';
import 'app_localizations_th.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fil'),
    Locale('id'),
    Locale('km'),
    Locale('ms'),
    Locale('my'),
    Locale('th'),
    Locale('vi'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Isyara'**
  String get appTitle;

  /// No description provided for @backButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backButtonLabel;

  /// No description provided for @accessibilitySettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Accessibility & Language'**
  String get accessibilitySettingsTitle;

  /// No description provided for @quickCountryPresetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick Country Presets'**
  String get quickCountryPresetsTitle;

  /// No description provided for @appLocaleLabel.
  ///
  /// In en, this message translates to:
  /// **'App Locale (UI & Speech)'**
  String get appLocaleLabel;

  /// No description provided for @signSystemLabel.
  ///
  /// In en, this message translates to:
  /// **'Sign System'**
  String get signSystemLabel;

  /// No description provided for @pocketBoostTitle.
  ///
  /// In en, this message translates to:
  /// **'Pocket Boost Haptics'**
  String get pocketBoostTitle;

  /// No description provided for @pocketBoostSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stronger 350-500 ms bursts when your phone is in a pocket'**
  String get pocketBoostSubtitle;

  /// No description provided for @themeModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Display Theme'**
  String get themeModeTitle;

  /// No description provided for @talkTableTitle.
  ///
  /// In en, this message translates to:
  /// **'Talk Table 180'**
  String get talkTableTitle;

  /// No description provided for @talkQuickWaitLabel.
  ///
  /// In en, this message translates to:
  /// **'One Moment'**
  String get talkQuickWaitLabel;

  /// No description provided for @talkQuickWaitMsg.
  ///
  /// In en, this message translates to:
  /// **'Please wait a moment.'**
  String get talkQuickWaitMsg;

  /// No description provided for @talkQuickSitLabel.
  ///
  /// In en, this message translates to:
  /// **'Please Sit'**
  String get talkQuickSitLabel;

  /// No description provided for @talkQuickSitMsg.
  ///
  /// In en, this message translates to:
  /// **'Please have a seat.'**
  String get talkQuickSitMsg;

  /// No description provided for @talkQuickSlowLabel.
  ///
  /// In en, this message translates to:
  /// **'Speak Slowly'**
  String get talkQuickSlowLabel;

  /// No description provided for @talkQuickSlowMsg.
  ///
  /// In en, this message translates to:
  /// **'Please speak more slowly.'**
  String get talkQuickSlowMsg;

  /// No description provided for @talkQuickRepeatLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get talkQuickRepeatLabel;

  /// No description provided for @talkQuickRepeatMsg.
  ///
  /// In en, this message translates to:
  /// **'Please repeat that once more.'**
  String get talkQuickRepeatMsg;

  /// No description provided for @clearSessionLabel.
  ///
  /// In en, this message translates to:
  /// **'Clear Session'**
  String get clearSessionLabel;

  /// No description provided for @bridgeQuickHello.
  ///
  /// In en, this message translates to:
  /// **'Hello'**
  String get bridgeQuickHello;

  /// No description provided for @bridgeQuickThankYou.
  ///
  /// In en, this message translates to:
  /// **'Thank You'**
  String get bridgeQuickThankYou;

  /// No description provided for @bridgeQuickHelp.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get bridgeQuickHelp;

  /// No description provided for @offlineVoiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Offline voice unavailable for this locale (visual text active)'**
  String get offlineVoiceUnavailable;

  /// No description provided for @offlineSttUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Offline speech pack unavailable; type or switch App Locale'**
  String get offlineSttUnavailable;

  /// No description provided for @videoClipFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Human sign clip not bundled for this sign yet'**
  String get videoClipFallbackTitle;

  /// No description provided for @use3dAvatarCta.
  ///
  /// In en, this message translates to:
  /// **'Use 3D Avatar'**
  String get use3dAvatarCta;

  /// No description provided for @dialectDictTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal Dialect Dictionary'**
  String get dialectDictTitle;

  /// No description provided for @exportJsonLabel.
  ///
  /// In en, this message translates to:
  /// **'Export JSON'**
  String get exportJsonLabel;

  /// No description provided for @importJsonLabel.
  ///
  /// In en, this message translates to:
  /// **'Import JSON'**
  String get importJsonLabel;

  /// No description provided for @leaderboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Leaderboard'**
  String get leaderboardTitle;

  /// No description provided for @filterGlobalLabel.
  ///
  /// In en, this message translates to:
  /// **'Global'**
  String get filterGlobalLabel;

  /// No description provided for @filterSignSystemLabel.
  ///
  /// In en, this message translates to:
  /// **'Sign System'**
  String get filterSignSystemLabel;

  /// No description provided for @filterCohortLabel.
  ///
  /// In en, this message translates to:
  /// **'Cohort'**
  String get filterCohortLabel;

  /// No description provided for @pack3dOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'3D Avatar demonstration active for this pack'**
  String get pack3dOnlyNotice;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'en',
    'fil',
    'id',
    'km',
    'ms',
    'my',
    'th',
    'vi',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fil':
      return AppLocalizationsFil();
    case 'id':
      return AppLocalizationsId();
    case 'km':
      return AppLocalizationsKm();
    case 'ms':
      return AppLocalizationsMs();
    case 'my':
      return AppLocalizationsMy();
    case 'th':
      return AppLocalizationsTh();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
