import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'l10n/app_localizations.dart';
import 'router/app_router.dart';
import 'services/feelsound_service.dart';
import 'services/firebase_sync_service.dart';
import 'services/gloss_rewriter_service.dart';
import 'services/local_storage_service.dart';
import 'services/sign_pack_manager.dart';
import 'services/sign_pack_registry_service.dart';
import 'services/sign_recognition_service.dart';
import 'services/tts_service.dart';
import 'services/wearable_alert_relay.dart';
import 'state/app_state.dart';
import 'theme/isyara_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = LocalStorageService();
  final firebaseSync = FirebaseSyncService();
  final appState = AppState(storage: storage, firebaseSync: firebaseSync);
  await appState.init();

  final signPackManager = SignPackManager();
  try {
    await signPackManager.init();
  } catch (e) {
    debugPrint('SignPackManager init warning: $e');
  }

  final signRecognitionService = SignRecognitionService()
    ..attachPackManager(signPackManager);
  unawaited(
    signRecognitionService.setActiveSignSystem(
      appState.settings.signSystemId,
      packManager: signPackManager,
    ),
  );

  final feelSoundService = FeelSoundService()
    ..attachWearableRelay(AndroidWearableAlertRelay());

  runApp(
    IsyaraApp(
      appState: appState,
      firebaseSyncService: firebaseSync,
      signPackManager: signPackManager,
      signRecognitionService: signRecognitionService,
      glossRewriterService: GlossRewriterService(),
      feelSoundService: feelSoundService,
      ttsService: TtsService(),
    ),
  );
}

class IsyaraApp extends StatefulWidget {
  final AppState appState;
  final FirebaseSyncService? firebaseSyncService;
  final SignPackManager? signPackManager;
  final SignRecognitionService signRecognitionService;
  final GlossRewriterService glossRewriterService;
  final FeelSoundService feelSoundService;
  final TtsService ttsService;

  const IsyaraApp({
    super.key,
    required this.appState,
    this.firebaseSyncService,
    this.signPackManager,
    required this.signRecognitionService,
    required this.glossRewriterService,
    required this.feelSoundService,
    required this.ttsService,
  });

  @override
  State<IsyaraApp> createState() => _IsyaraAppState();
}

class _IsyaraAppState extends State<IsyaraApp> {
  late final SignPackManager _packManager;
  String? _lastSignSystemId;
  String? _lastLocaleCode;
  bool? _lastPocketBoost;
  bool? _lastHaptic;
  bool? _lastEq;

  @override
  void initState() {
    super.initState();
    _packManager = widget.signPackManager ?? SignPackManager();
    widget.signRecognitionService.attachPackManager(_packManager);
    widget.appState.addListener(_syncServicesWithSettings);
    _syncServicesWithSettings();
  }

  @override
  void dispose() {
    widget.appState.removeListener(_syncServicesWithSettings);
    super.dispose();
  }

  void _syncServicesWithSettings() {
    final s = widget.appState.settings;
    if (_lastSignSystemId != s.signSystemId) {
      _lastSignSystemId = s.signSystemId;
      unawaited(
        widget.signRecognitionService.setActiveSignSystem(
          s.signSystemId,
          packManager: _packManager,
        ),
      );
    }
    if (_lastLocaleCode != s.appLocaleCode) {
      _lastLocaleCode = s.appLocaleCode;
      unawaited(widget.ttsService.setAppLocale(s.appLocaleCode));
    }
    if (_lastPocketBoost != s.pocketBoostEnabled) {
      _lastPocketBoost = s.pocketBoostEnabled;
      widget.feelSoundService.setPocketBoostEnabled(s.pocketBoostEnabled);
    }
    if (_lastHaptic != s.hapticEnabled) {
      _lastHaptic = s.hapticEnabled;
      widget.feelSoundService.setHapticEnabled(s.hapticEnabled);
    }
    if (_lastEq != s.conductiveEqEnabled) {
      _lastEq = s.conductiveEqEnabled;
      widget.feelSoundService.setConductiveEq(s.conductiveEqEnabled);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: widget.appState),
        Provider<FirebaseSyncService>.value(
          value: widget.firebaseSyncService ?? FirebaseSyncService(),
        ),
        ChangeNotifierProvider<SignPackManager>.value(value: _packManager),
        Provider<SignPackRegistryService>(
          create: (_) => SignPackRegistryService(),
        ),
        Provider<SignRecognitionService>.value(
          value: widget.signRecognitionService,
        ),
        Provider<GlossRewriterService>.value(
          value: widget.glossRewriterService,
        ),
        Provider<FeelSoundService>.value(value: widget.feelSoundService),
        Provider<TtsService>.value(value: widget.ttsService),
      ],
      child: Consumer<AppState>(
        builder: (context, state, _) {
          final settings = state.settings;
          final tallScript = settings.needsTallLineHeight;
          final resolvedMode = settings.highContrast
              ? ThemeMode.dark
              : switch (settings.themeMode) {
                  'light' => ThemeMode.light,
                  'dark' => ThemeMode.dark,
                  _ => ThemeMode.system,
                };
          return MaterialApp(
            title: 'Isyara',
            debugShowCheckedModeBanner: false,
            locale: settings.flutterLocale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: settings.highContrast
                ? IsyaraTheme.highContrast(tallScript: tallScript)
                : IsyaraTheme.light(tallScript: tallScript),
            darkTheme: settings.highContrast
                ? IsyaraTheme.highContrast(tallScript: tallScript)
                : IsyaraTheme.dark(tallScript: tallScript),
            themeMode: resolvedMode,
            initialRoute: state.needsProfileCompletion
                ? '/complete-profile'
                : (state.isAuthenticated ? '/' : '/auth'),
            onGenerateRoute: AppRouter.onGenerateRoute,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(settings.textScale),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
          );
        },
      ),
    );
  }
}
