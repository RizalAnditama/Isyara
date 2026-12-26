import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:isyara_app/l10n/app_localizations.dart';
import 'package:isyara_app/screens/pengaturan_aksesibilitas_screen.dart';
import 'package:isyara_app/screens/sign_pack_catalog_screen.dart';
import 'package:isyara_app/services/feelsound_service.dart';
import 'package:isyara_app/services/local_storage_service.dart';
import 'package:isyara_app/services/sign_pack_manager.dart';
import 'package:isyara_app/services/sign_pack_registry_service.dart';
import 'package:isyara_app/state/app_state.dart';
import 'package:isyara_app/theme/isyara_theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Pack Catalog UI displays metadata and unlocks installed ASEAN pack',
      (tester) async {
    final tempRoot = Directory.systemTemp.createTempSync('isyara_pack_ui_');
    addTearDown(() {
      if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
    });

    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    final packManager = SignPackManager();
    final registry = SignPackRegistryService();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: appState),
          Provider<FeelSoundService>(create: (_) => FeelSoundService()),
          ChangeNotifierProvider<SignPackManager>.value(value: packManager),
          Provider<SignPackRegistryService>.value(value: registry),
        ],
        child: MaterialApp(
          locale: appState.settings.flutterLocale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: IsyaraTheme.light(),
          home: SignPackCatalogScreen(packsRootOverride: tempRoot),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Filipino Sign Language (FSL)'), findsOneWidget);
    expect(find.textContaining('CC BY 4.0'), findsWidgets);
    expect(find.textContaining('Isyara Open Review'), findsWidgets);
    expect(find.textContaining('KB'), findsWidgets);

    Future<void> settleRealIo() async {
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Install FSL pack from catalog
    final installBtn = find.text('PASANG').first;
    await tester.tap(installBtn);
    await settleRealIo();

    expect(packManager.getPack('fil'), isNotNull);
    expect(find.text('AKTIFKAN'), findsOneWidget);
    expect(find.text('HAPUS'), findsOneWidget);

    await tester.tap(find.text('AKTIFKAN'));
    await settleRealIo();
    expect(appState.settings.signSystemId, 'fil');
    expect(find.text('AKTIF'), findsOneWidget);

    await tester.tap(find.text('HAPUS'));
    await settleRealIo();
    expect(packManager.getPack('fil'), isNull);
    expect(appState.settings.signSystemId, 'bisindo');
    expect(tester.takeException(), isNull);
  });

  testWidgets('PengaturanAksesibilitasScreen opens Sign Pack Catalog action',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    final packManager = SignPackManager();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: appState),
          Provider<FeelSoundService>(create: (_) => FeelSoundService()),
          ChangeNotifierProvider<SignPackManager>.value(value: packManager),
          Provider<SignPackRegistryService>(
            create: (_) => SignPackRegistryService(),
          ),
        ],
        child: MaterialApp(
          locale: appState.settings.flutterLocale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: IsyaraTheme.light(),
          home: const PengaturanAksesibilitasScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('KATALOG PAKET ASEAN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
