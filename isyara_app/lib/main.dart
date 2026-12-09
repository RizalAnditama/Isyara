import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'router/app_router.dart';
import 'services/feelsound_service.dart';
import 'services/firebase_sync_service.dart';
import 'services/gloss_rewriter_service.dart';
import 'services/local_storage_service.dart';
import 'services/sign_recognition_service.dart';
import 'services/tts_service.dart';
import 'state/app_state.dart';
import 'theme/isyara_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = LocalStorageService();
  final firebaseSync = FirebaseSyncService();
  final appState = AppState(storage: storage, firebaseSync: firebaseSync);
  await appState.init();

  runApp(
    IsyaraApp(
      appState: appState,
      firebaseSyncService: firebaseSync,
      signRecognitionService: SignRecognitionService(),
      glossRewriterService: GlossRewriterService(),
      feelSoundService: FeelSoundService(),
      ttsService: TtsService(),
    ),
  );
}

class IsyaraApp extends StatelessWidget {
  final AppState appState;
  final FirebaseSyncService? firebaseSyncService;
  final SignRecognitionService signRecognitionService;
  final GlossRewriterService glossRewriterService;
  final FeelSoundService feelSoundService;
  final TtsService ttsService;

  const IsyaraApp({
    super.key,
    required this.appState,
    this.firebaseSyncService,
    required this.signRecognitionService,
    required this.glossRewriterService,
    required this.feelSoundService,
    required this.ttsService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: appState),
        Provider<FirebaseSyncService>.value(
          value: firebaseSyncService ?? FirebaseSyncService(),
        ),
        Provider<SignRecognitionService>.value(value: signRecognitionService),
        Provider<GlossRewriterService>.value(value: glossRewriterService),
        Provider<FeelSoundService>.value(value: feelSoundService),
        Provider<TtsService>.value(value: ttsService),
      ],
      child: Consumer<AppState>(
        builder: (context, state, _) {
          final settings = state.settings;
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
            theme: settings.highContrast
                ? IsyaraTheme.highContrast()
                : IsyaraTheme.light(),
            darkTheme: settings.highContrast
                ? IsyaraTheme.highContrast()
                : IsyaraTheme.dark(),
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
