import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:isyara_app/data/bisindo_curriculum.dart';
import 'package:isyara_app/l10n/app_localizations.dart';
import 'package:isyara_app/main.dart';
import 'package:isyara_app/router/app_router.dart';
import 'package:isyara_app/screens/complete_profile_screen.dart';
import 'package:isyara_app/screens/feelsound_demo_screen.dart';
import 'package:isyara_app/screens/feelsound_musik_taktil_screen.dart';
import 'package:isyara_app/screens/feelsound_radar_musik_taktil_screen.dart';
import 'package:isyara_app/screens/leaderboard_screen.dart';
import 'package:isyara_app/screens/lesson_peragaan_gerakan_screen.dart';
import 'package:isyara_app/screens/main_shell_screen.dart';
import 'package:isyara_app/screens/mode_jembatan_komunikasi_screen.dart';
import 'package:isyara_app/screens/mode_meja_bicara_screen.dart';
import 'package:isyara_app/screens/pengaturan_aksesibilitas_screen.dart';
import 'package:isyara_app/screens/streak_screen.dart';
import 'package:isyara_app/services/feelsound_service.dart';
import 'package:isyara_app/services/gloss_rewriter_service.dart';
import 'package:isyara_app/services/local_storage_service.dart';
import 'package:isyara_app/services/sign_recognition_service.dart';
import 'package:isyara_app/services/tts_service.dart';
import 'package:isyara_app/state/app_state.dart';
import 'package:isyara_app/theme/isyara_theme.dart';
import 'package:isyara_app/widgets/isyara_components.dart';
import 'package:isyara_app/widgets/isyara_virtual_keyboard.dart';

Widget _wrapWithAppProviders({
  required AppState appState,
  required Widget child,
  bool highContrast = false,
  double textScale = 1.0,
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
      locale: appState.settings.flutterLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: highContrast
          ? IsyaraTheme.highContrast(tallScript: appState.settings.needsTallLineHeight)
          : IsyaraTheme.light(tallScript: appState.settings.needsTallLineHeight),
      onGenerateRoute: AppRouter.onGenerateRoute,
      builder: (context, widgetChild) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: widgetChild ?? const SizedBox.shrink(),
        );
      },
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'First launch opens AuthScreen with no pre-filled profile; registering opens clean Home',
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

    expect(appState.isAuthenticated, isFalse);
    expect(find.text('Isyara'), findsOneWidget);
    expect(find.text('DAFTAR'), findsNWidgets(2));
    expect(find.text('Nadia Putri'), findsNothing);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));
    expect(find.text('LANJUTKAN DENGAN GOOGLE'), findsOneWidget);
    expect(find.text('Masuk Tanpa Akun (Offline)'), findsOneWidget);
    await tester.enterText(fields.at(0), 'Rizal Anditama');
    await tester.enterText(fields.at(1), 'rizal');
    await tester.enterText(fields.at(3), '12345');
    await tester.tap(find.text('DAFTAR').last);
    await tester.pumpAndSettle();

    expect(appState.isAuthenticated, isTrue);
    expect(find.text('Cek Kamera Kanan & Kiri'), findsOneWidget);
    await tester.tap(find.text('SUDAH BENAR, LANJUTKAN'));
    await tester.pumpAndSettle();

    expect(appState.settings.cameraCalibrated, isTrue);
    expect(appState.xp, 0);
    expect(appState.streak, 0);
    expect(find.text('Sapaan Dasar'), findsOneWidget);
    expect(find.byType(IsyaraMascotAvatar), findsNothing);
    expect(find.text('BISINDO'), findsNothing);
    expect(find.textContaining('Kartu Darurat Tuli'), findsNothing);
    expect(find.textContaining('IsyaraAI'), findsNothing);
    expect(find.text('Belajar'), findsOneWidget);
    expect(find.text('Jembatan'), findsOneWidget);
    expect(find.text('Kamus'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);

    // Tapping unit banner displays unit switcher list with Units 1-3
    await tester.tap(find.text('Sapaan Dasar'));
    await tester.pumpAndSettle();
    expect(find.text('Daftar Unit'), findsOneWidget);
    expect(find.text('Keluarga & Identitas'), findsOneWidget);
    expect(find.text('Layanan Publik'), findsOneWidget);
  });

  testWidgets('StreakScreen and LeaderboardScreen render cleanly at 1.5x text scale',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    await appState.register(
      name: 'Rizal Anditama',
      username: 'rizal',
      password: 'secret',
    );
    await appState.completeLesson('halo', 15);

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        textScale: 1.5,
        child: const StreakScreen(),
      ),
    );
    await tester.pump();
    expect(find.text('Streak'), findsOneWidget);
    expect(find.text('Hari Streak'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        textScale: 1.5,
        child: const LeaderboardScreen(),
      ),
    );
    await tester.pump();
    expect(find.text('Papan Peringkat'), findsOneWidget);
    expect(find.text('Rizal Anditama'), findsOneWidget);
    expect(find.text('15 XP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ModeMejaBicaraScreen supports direct typing on both sides and Instant Privacy Wipe',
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

    // Direct typing from Bottom side (Deaf user) updates 180deg Top display
    await tester.enterText(
      find.widgetWithText(TextField, 'Ketik pesan Anda...'),
      'Halo permisi',
    );
    await tester.tap(find.bySemanticsLabel('Kirim pesan Anda'));
    await tester.pump();
    expect(find.text('"Halo permisi"'), findsOneWidget);

    // Direct typing from Top 180deg side (Hearing speaker) updates Bottom caption
    await tester.enterText(
      find.widgetWithText(TextField, 'Ketik balasan petugas...'),
      'Sebentar ya',
    );
    await tester.tap(find.bySemanticsLabel('Kirim balasan lawan bicara'));
    await tester.pump();
    expect(find.text('"Sebentar ya"'), findsOneWidget);

    expect(find.text('Akhiri & Hapus Sesi'), findsOneWidget);
    await tester.tap(find.text('Akhiri & Hapus Sesi'));
    await tester.pump();

    expect(find.text('Sesi dihapus.'), findsOneWidget);
    expect(find.text('Riwayat percakapan bersih.'), findsOneWidget);
  });

  testWidgets(
      'ModeMejaBicaraScreen opens 180-degree rotated virtual keyboard for Petugas',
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

    expect(find.byType(IsyaraVirtualKeyboard), findsNothing);

    final petugasFieldFinder =
        find.widgetWithText(TextField, 'Ketik balasan petugas...');
    final petugasField = tester.widget<TextField>(petugasFieldFinder);
    expect(petugasField.keyboardType, TextInputType.none);

    await tester.tap(petugasFieldFinder);
    await tester.pump();

    final keyboardFinder = find.byType(IsyaraVirtualKeyboard);
    expect(keyboardFinder, findsOneWidget);

    final rotatedBox = tester.widget<RotatedBox>(
      find
          .ancestor(
            of: keyboardFinder,
            matching: find.byType(RotatedBox),
          )
          .first,
    );
    expect(rotatedBox.quarterTurns, 2);

    // Type "Halx", backspace -> "Hal", type "o", send -> "Halo"
    Future<void> tapKey(String label) async {
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pump();
    }

    await tapKey('H');
    await tapKey('a');
    await tapKey('l');
    await tapKey('x');
    await tapKey('Hapus');
    await tapKey('o');

    expect(
      tester.widget<TextField>(petugasFieldFinder).controller?.text,
      'Halo',
    );

    await tapKey('Kirim');
    await tester.pumpAndSettle();
    expect(find.text('"Halo"'), findsOneWidget);
    expect(find.byType(IsyaraVirtualKeyboard), findsNothing);
    expect(
      tester.widget<TextField>(petugasFieldFinder).controller?.text,
      isEmpty,
    );

    // Toggle symbol/number mode, then close button
    await tester.tap(petugasFieldFinder);
    await tester.pumpAndSettle();
    expect(keyboardFinder, findsOneWidget);

    await tapKey('Simbol dan angka');
    expect(find.text('1'), findsOneWidget);

    await tapKey('Tutup keyboard');
    await tester.pumpAndSettle();
    expect(keyboardFinder, findsNothing);

    // Focusing Deaf user's bottom TextField dismisses Petugas virtual keyboard
    await tester.tap(petugasFieldFinder);
    await tester.pumpAndSettle();
    expect(keyboardFinder, findsOneWidget);

    await tester.tap(find.widgetWithText(TextField, 'Ketik pesan Anda...'));
    await tester.pumpAndSettle();
    expect(keyboardFinder, findsNothing);
    expect(tester.takeException(), isNull);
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

    await tester.tap(find.text('USA / Intl (ASL)'));
    await tester.pump();
    expect(appState.settings.appLocaleCode, 'en-US');
    expect(appState.settings.signSystemId, 'asl');

    await tester.tap(find.text('MS'));
    await tester.pump();
    expect(appState.settings.appLocaleCode, 'ms-MY');
    expect(appState.settings.signSystemId, 'asl');

    final firstSwitch = find.byType(Switch).first;
    await tester.ensureVisible(firstSwitch);
    await tester.pumpAndSettle();
    await tester.tap(firstSwitch);
    await tester.pump();

    expect(appState.settings.highContrast, isTrue);

    final gelapBtn = find.text('Gelap');
    await tester.ensureVisible(gelapBtn);
    await tester.pumpAndSettle();
    await tester.tap(gelapBtn);
    await tester.pump();
    expect(appState.settings.themeMode, 'dark');
  });

  testWidgets('FeelSoundMusikTaktilScreen renders surrounding-sound tactile converter cleanly',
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

    expect(find.text('SPEKTRUM SUARA SEKITAR'), findsOneWidget);
    expect(find.text('Semua Suara'), findsOneWidget);
    expect(find.text('Sensitivitas Getaran'), findsOneWidget);
    expect(find.text('Conductive EQ (1–3 kHz)'), findsOneWidget);
    expect(find.text('MULAI SUARA TAKTIL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FeelSoundRadarScreen toggles category switches, supports horizontal swipe, and persists active modes across unmount',
      (tester) async {
    const permChannel = MethodChannel('flutter.baseflow.com/permissions/methods');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      permChannel,
      (call) async {
        if (call.method == 'requestPermissions') {
          final list = (call.arguments as List?) ?? const [];
          return <int, int>{for (final item in list) item as int: 1};
        }
        if (call.method == 'checkPermissionStatus') {
          return 1;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        permChannel,
        null,
      ),
    );

    const audioStreamMethod = MethodChannel('isyara/audio_stream');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      audioStreamMethod,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        audioStreamMethod,
        null,
      ),
    );

    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    final feelSound = FeelSoundService();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: appState),
          Provider<SignRecognitionService>(
            create: (_) => SignRecognitionService(),
          ),
          Provider<GlossRewriterService>(
            create: (_) => GlossRewriterService(),
          ),
          Provider<FeelSoundService>.value(value: feelSound),
          Provider<TtsService>(
            create: (_) => TtsService(),
          ),
        ],
        child: MaterialApp(
          theme: IsyaraTheme.light(),
          onGenerateRoute: AppRouter.onGenerateRoute,
          home: const FeelSoundRadarScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Switch), findsNWidgets(4));
    expect(find.text('Terdeteksi'), findsNothing);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(find.text('Terdeteksi'), findsNothing);
    expect(find.text('Mati'), findsOneWidget);

    // Swipe horizontally from Radar Suara -> Suara Taktil
    await tester.fling(find.byType(PageView), const Offset(-500, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('SPEKTRUM SUARA SEKITAR'), findsOneWidget);
    expect(find.text('MULAI SUARA TAKTIL'), findsOneWidget);

    // Start Suara Taktil and swipe back to Radar Suara -> remains active!
    await tester.tap(find.text('MULAI SUARA TAKTIL'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pumpAndSettle();
    expect(feelSound.isAmbientTactileMode, isTrue);

    await tester.fling(find.byType(PageView), const Offset(500, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('MULAI RADAR'), findsOneWidget);

    await tester.tap(find.text('MULAI RADAR'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pumpAndSettle();
    expect(feelSound.isRadarActive, isTrue);

    // Unmounting screen (simulating leaving page/closing UI) MUST NOT stop Radar or Tactile!
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(feelSound.isRadarActive, isTrue);
    expect(feelSound.isAmbientTactileMode, isTrue);

    // Re-open and navigate to Demo cleanly
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: appState),
          Provider<SignRecognitionService>(
            create: (_) => SignRecognitionService(),
          ),
          Provider<GlossRewriterService>(
            create: (_) => GlossRewriterService(),
          ),
          Provider<FeelSoundService>.value(value: feelSound),
          Provider<TtsService>(
            create: (_) => TtsService(),
          ),
        ],
        child: MaterialApp(
          theme: IsyaraTheme.light(),
          onGenerateRoute: AppRouter.onGenerateRoute,
          home: const FeelSoundRadarScreen(),
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('PERGI KE DEMO'));
    await tester.tap(find.text('PERGI KE DEMO'));
    await tester.pumpAndSettle();

    expect(find.byType(FeelSoundDemoScreen), findsOneWidget);
    expect(find.text('Demo FeelSound'), findsOneWidget);
    expect(find.text('UJI SIRINE & ALARM'), findsOneWidget);
    await tester.tap(find.text('UJI SIRINE & ALARM'));
    await tester.pump();
    expect(find.text('Sirine & Alarm Terdeteksi'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => feelSound.dispose());
  });

  testWidgets('ModeJembatanKomunikasiScreen progressively highlights Teks -> Isyarat words',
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
    // GlossRewriter reorders "Tolong saya" -> ["Saya", "Tolong"]; first cycle highlights "Saya".
    expect(find.text('Saya', findRichText: true), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(IsyaraCard),
        matching: find.text('Tolong'),
      ),
      findsNothing,
    );

    final sayaWidgetBefore = tester.widget<Text>(find.text('Saya'));
    expect(sayaWidgetBefore.style?.color, IsyaraPalette.light.secondary);

    // Advance past 1 playback cycle (~2.5s) to reveal "Tolong" in blue & dim "Saya".
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();

    final tolongAfterFinder = find.descendant(
      of: find.byType(IsyaraCard),
      matching: find.text('Tolong'),
    );
    expect(tolongAfterFinder, findsOneWidget);
    final tolongWidget = tester.widget<Text>(tolongAfterFinder);
    expect(tolongWidget.style?.color, IsyaraPalette.light.secondary);
    final sayaWidgetAfter = tester.widget<Text>(find.text('Saya'));
    expect(
      sayaWidgetAfter.style?.color,
      IsyaraPalette.light.onSurfaceVariant.withValues(alpha: 0.65),
    );
  });

  testWidgets('LessonPeragaanGerakanScreen keeps speed chips horizontally aligned',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: LessonPeragaanGerakanScreen(
          word: BisindoCurriculum.findById('halo'),
        ),
      ),
    );
    await tester.pump();

    final pos05 = tester.getTopLeft(find.text('0.5x'));
    final pos10 = tester.getTopLeft(find.text('1.0x'));
    expect(pos05.dy, closeTo(pos10.dy, 2.0));
    expect(pos05.dx, lessThan(pos10.dx));
    expect(find.text('LANGKAH GERAKAN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MainShellScreen supports horizontal swipe and navbar animated swipe',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    await appState.continueAsGuest();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: const MainShellScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Sapaan Dasar'), findsOneWidget);

    final headerBefore = tester.getTopLeft(find.byType(IsyaraGamifiedHeader));
    final bottomNavBefore = tester.getTopLeft(find.byType(IsyaraBottomNav));

    // Horizontal swipe left moves from Belajar -> Jembatan without moving top or bottom navbars
    await tester.drag(find.byType(PageView), const Offset(-450, 0));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getTopLeft(find.byType(IsyaraGamifiedHeader)), headerBefore);
    expect(tester.getTopLeft(find.byType(IsyaraBottomNav)), bottomNavBefore);
    await tester.pumpAndSettle();
    expect(find.text('TERJEMAHAN LIVE'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(IsyaraGamifiedHeader)), headerBefore);
    expect(tester.getTopLeft(find.byType(IsyaraBottomNav)), bottomNavBefore);

    // Tapping Profil in BottomNav animates cleanly to ProfilPenggunaScreen (Guest)
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Mode Offline (Tamu)'), findsOneWidget);
    expect(find.text('DAFTAR UNTUK MASUK LEADERBOARD'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(IsyaraGamifiedHeader)), headerBefore);
    expect(tester.getTopLeft(find.byType(IsyaraBottomNav)), bottomNavBefore);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'LessonPeragaanGerakanScreen shows single-word tutorial (no upfront dump) and switches A/B variants',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    await appState.completeLesson('halo', 15);
    await appState.completeLesson('terima_kasih', 15);

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: LessonPeragaanGerakanScreen(
          word: BisindoCurriculum.findById('maaf'),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('KOSAKATA BARU'), findsOneWidget);
    expect(find.text('Maaf'), findsOneWidget);
    expect(find.text('1/3'), findsNothing);
    expect(find.textContaining('TUTORIAL BERIKUTNYA'), findsNothing);
    expect(find.text('PRAKTIKKAN DENGAN KAMERA'), findsOneWidget);

    expect(appState.settings.demoVariant, 'avatar_3d');
    await tester.tap(find.text('Video Manusia'));
    await tester.pump();
    expect(appState.settings.demoVariant, 'human_video');
    expect(find.text('Gunakan Avatar 3D'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeLearningPathScreen supports lazy infinite scroll across all units',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    await appState.continueAsGuest();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: const MainShellScreen(),
      ),
    );
    await tester.pump();

    expect(find.byType(ListView), findsOneWidget);
    expect(find.text('Sapaan Dasar'), findsOneWidget);

    // Scrolling vertically through the lazy ListView reveals Unit 2 and Unit 3
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    expect(find.textContaining('Keluarga & Identitas'), findsWidgets);

    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    expect(find.textContaining('Layanan Publik'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CompleteProfileScreen renders Name, Username, and Sign-out action cleanly',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();

    await tester.pumpWidget(
      _wrapWithAppProviders(
        appState: appState,
        child: const CompleteProfileScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Lengkapi Profil'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('SIMPAN & LANJUTKAN'), findsOneWidget);
    expect(find.text('Keluar / Ganti Akun'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
