import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:isyara_app/data/bisindo_curriculum.dart';
import 'package:isyara_app/l10n/app_localizations.dart';
import 'package:isyara_app/models/sign_system_pack.dart';
import 'package:isyara_app/services/local_storage_service.dart';
import 'package:isyara_app/services/sign_pack_manager.dart';
import 'package:isyara_app/state/app_state.dart';
import 'package:isyara_app/theme/isyara_theme.dart';
import 'package:isyara_app/widgets/human_sign_video_player.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('resolveLocalPackClipFile locates existing pack mp4 before bundled fallback',
      () async {
    final tmpDir = Directory.systemTemp.createTempSync('isyara_vid_clip_');
    try {
      final videosDir = Directory('${tmpDir.path}/videos');
      videosDir.createSync(recursive: true);
      final clipFile = File('${videosDir.path}/halo.mp4');
      clipFile.writeAsBytesSync(const [0, 0, 0, 24]);

      final pack = InstalledSignPack(
        manifest: SignSystemPackManifest(
          schemaVersion: '1.0',
          signSystemId: 'fil',
          iso639_3: 'psp',
          displayName: 'FSL',
          defaultAppLocale: 'fil-PH',
          packVersion: '1.0.0',
          minAppSchemaVersion: 1,
          license: 'CC BY 4.0',
          recognitionMode: 'fastdtw_only',
          attribution: const SignPackAttribution(organization: 'Isyara'),
          fileChecksums: const {},
        ),
        isBuiltIn: false,
        localDirectoryPath: tmpDir.path,
        hasVideoClips: true,
      );

      final found = await HumanSignVideoPlayer.resolveLocalPackClipFile(
        conceptId: 'halo',
        installedPack: pack,
      );
      expect(found, isNotNull);
      expect(found!.path.replaceAll('\\', '/'), clipFile.path.replaceAll('\\', '/'));

      final missing = await HumanSignVideoPlayer.resolveLocalPackClipFile(
        conceptId: 'tidak_ada',
        installedPack: pack,
      );
      expect(missing, isNull);
    } finally {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    }
  });

  testWidgets('HumanSignVideoPlayer fallback CTA switches demoVariant to avatar_3d',
      (tester) async {
    final appState = AppState(storage: LocalStorageService());
    await appState.init();
    await appState.updateSettings(
      appState.settings.copyWith(demoVariant: 'human_video'),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: appState),
          ChangeNotifierProvider<SignPackManager>(
            create: (_) => SignPackManager(),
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
          home: Scaffold(
            body: HumanSignVideoPlayer(
              word: SignSystemCatalog.findById('halo', signSystemId: 'asl'),
              speed: 0.5,
              loop: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Gunakan Avatar 3D'), findsOneWidget);
    await tester.tap(find.text('Gunakan Avatar 3D'));
    await tester.pump();
    expect(appState.settings.demoVariant, 'avatar_3d');
    expect(tester.takeException(), isNull);
  });
}
