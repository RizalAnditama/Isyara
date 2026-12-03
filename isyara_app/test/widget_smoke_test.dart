import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:isyara_app/main.dart';
import 'package:isyara_app/screens/feelsound_musik_taktil_screen.dart';
import 'package:isyara_app/screens/mode_jembatan_komunikasi_screen.dart';
import 'package:isyara_app/screens/mode_meja_bicara_screen.dart';
import 'package:isyara_app/screens/pengaturan_aksesibilitas_screen.dart';
import 'package:isyara_app/services/feelsound_service.dart';
import 'package:isyara_app/services/gloss_rewriter_service.dart';
import 'package:isyara_app/services/local_storage_service.dart';
import 'package:isyara_app/services/sign_recognition_service.dart';
import 'package:isyara_app/services/tts_service.dart';
import 'package:isyara_app/state/app_state.dart';
import 'package:isyara_app/theme/isyara_theme.dart';

Widget _wrapWithAppProviders({
  required AppState appState,
  required Widget child,
  bool highContrast = false,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: appState),
      Provider<SignRecognitionService>(
        create: (_) => SignRecognitionService(),
      ),
      Provider<GlossRewriterService>(
        create: (_) => GlossRewriterService(),
      ),
      Provider<FeelSoundService>(
        create: (_) => FeelSoundService(),
      ),
      Provider<TtsService>(
        create: (_) => TtsService(),
      ),
    ],
    child: MaterialApp(
      theme: highContrast ? IsyaraTheme.highContrast() : IsyaraTheme.light(),
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HomeLearningPathScreen renders Units and zero IsyaraAI text',
      (tester) async {
    final storage = LocalStorageService();
    final appState = AppState(storage: storage);
    await appState.init();

    await tester.pumpWidget(
      IsyaraApp(
        appState: appState,
        signRecognitionService: SignRecognitionService(),
        glossRewriterService: GlossRewriterService(),
        feelSoundService: FeelSoundService(),
        ttsService: TtsService(),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Sapaan Dasar'), findsOneWidget);
    expect(find.textContaining('IsyaraAI'), findsNothing);
    expect(find.text('Belajar'), findsWidgets);
    expect(find.text('Jembatan'), findsOneWidget);
    expect(find.text('Kamus'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
  });

  testWidgets('ModeMejaBicaraScreen performs Instant Privacy Wipe',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: const ModeMejaBicaraScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Akhiri & Hapus Sesi'), findsOneWidget);
    await tester.tap(find.text('Akhiri & Hapus Sesi'));
    await tester.pump();

    expect(find.text('Sesi dihapus.'), findsOneWidget);
    expect(find.text('Riwayat percakapan bersih.'), findsOneWidget);
  });

  testWidgets('PengaturanAksesibilitasScreen toggles High Contrast Mode live',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: const PengaturanAksesibilitasScreen(),
      ),
    );
    await tester.pump();

    expect(appState.settings.highContrast, isFalse);
    expect(find.text('Kontras Tinggi'), findsOneWidget);
    expect(find.textContaining('non-medis'), findsWidgets);

    final firstSwitch = find.byType(Switch).first;
    await tester.tap(firstSwitch);
    await tester.pump();

    expect(appState.settings.highContrast, isTrue);
  });

  testWidgets('FeelSoundMusikTaktilScreen renders in High Contrast & shows non-medical disclaimer',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        highContrast: true,
        child: const FeelSoundMusikTaktilScreen(),
      ),
    );
    await tester.pump();

    expect(find.textContaining('SUB-BASS FFT'), findsOneWidget);
    expect(find.textContaining('Catatan Non-Medis'), findsOneWidget);
    expect(find.textContaining('Conductive EQ'), findsOneWidget);
  });

  testWidgets('ModeJembatanKomunikasiScreen switches to Teks -> Isyarat tab',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: const ModeJembatanKomunikasiScreen(),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('TEKS → ISYARAT'));
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
  });
}
