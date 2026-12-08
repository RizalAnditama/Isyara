import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:isyara_app/data/bisindo_curriculum.dart';
import 'package:isyara_app/models/bisindo_handshape.dart';
import 'package:isyara_app/models/recognition_models.dart';
import 'package:isyara_app/services/firebase_sync_service.dart';
import 'package:isyara_app/services/local_storage_service.dart';
import 'package:isyara_app/services/sign_recognition_service.dart';
import 'package:isyara_app/state/app_state.dart';
import 'package:isyara_app/theme/isyara_theme.dart';
import 'package:isyara_app/widgets/ar_trajectory_painter.dart';
import 'package:isyara_app/widgets/hand_3d_painter.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Auth & Sequential Lock/Unlock Progression', () {
    test('New account starts at 0 XP, 0 streak, and only Unit 1 Lesson 1 unlocked',
        () async {
      final appState = AppState(storage: LocalStorageService());
      await appState.init();

      expect(appState.isAuthenticated, isFalse);

      final err = await appState.register(
        name: 'Budi Santoso',
        username: 'budi',
        password: 'password123',
      );
      expect(err, isNull);
      expect(appState.isAuthenticated, isTrue);
      expect(appState.xp, 0);
      expect(appState.streak, 0);
      expect(appState.completedWordIds, isEmpty);

      expect(appState.isUnitUnlocked(0), isTrue);
      expect(appState.isUnitUnlocked(1), isFalse);
      expect(appState.isUnitUnlocked(2), isFalse);

      expect(appState.isWordUnlocked('halo'), isTrue);
      expect(appState.isWordUnlocked('terima_kasih'), isFalse);
      expect(appState.isBossUnlocked(BisindoCurriculum.units[0]), isFalse);
    });

    test('Completing Unit 1 lessons -> Boss unlocks Unit 2 Lesson 1 & persists across logout/login',
        () async {
      final storage = LocalStorageService();
      final appState = AppState(storage: storage);
      await appState.init();

      await appState.register(
        name: 'Ayu Lestari',
        username: 'ayu',
        password: 'mypw',
      );

      final unit1 = BisindoCurriculum.units[0];
      for (var i = 0; i < unit1.words.length; i++) {
        final w = unit1.words[i];
        expect(appState.isWordUnlocked(w.id), isTrue);
        await appState.completeLesson(w.id, 15);
        if (i + 1 < unit1.words.length) {
          expect(appState.isWordUnlocked(unit1.words[i + 1].id), isTrue);
        }
      }

      expect(appState.streak, 1);
      expect(appState.isBossUnlocked(unit1), isTrue);
      expect(appState.isUnitUnlocked(1), isFalse);

      // Complete Boss Level of Unit 1
      await appState.completeLesson(unit1.bossScenario.id, unit1.bossScenario.xpReward);
      expect(appState.isUnitUnlocked(1), isTrue);
      expect(appState.isWordUnlocked('saya'), isTrue);
      expect(appState.isWordUnlocked('teman'), isFalse);

      final savedXp = appState.xp;
      await appState.logout();
      expect(appState.isAuthenticated, isFalse);
      expect(appState.xp, 0);

      final badPw = await appState.login(username: 'ayu', password: 'wrong');
      expect(badPw, isNotNull);

      final okLogin = await appState.login(username: 'ayu', password: 'mypw');
      expect(okLogin, isNull);
      expect(appState.isAuthenticated, isTrue);
      expect(appState.xp, savedXp);
      expect(appState.streak, 1);
      expect(appState.isUnitUnlocked(1), isTrue);
    });
  });

  group('2-Hand LandmarkFrame & SkeletonLandmarkPainter', () {
    testWidgets('LandmarkFrame supports 2 hands (42 points) and SkeletonLandmarkPainter paints cleanly',
        (tester) async {
      final hand1 = List<Offset>.generate(
        21,
        (i) => Offset(0.25 + (i % 5) * 0.02, 0.55 - (i ~/ 5) * 0.04),
      );
      final hand2 = List<Offset>.generate(
        21,
        (i) => Offset(0.65 + (i % 5) * 0.02, 0.55 - (i ~/ 5) * 0.04),
      );

      final frame = LandmarkFrame(
        features144: List<double>.filled(144, 0.0),
        hands2D: [hand1, hand2],
        frameAspectRatio: 0.75,
        nmmSignal: const NmmSignal(),
        timestampMs: 123456,
      );

      expect(frame.hasHand, isTrue);
      expect(frame.detectedHandCount, 2);
      expect(frame.handPoints2D.length, 42);

      await tester.pumpWidget(
        MaterialApp(
          theme: IsyaraTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 360,
                child: CustomPaint(
                  painter: SkeletonLandmarkPainter(
                    hands: frame.hands2D,
                    frameAspectRatio: frame.frameAspectRatio,
                    palette: IsyaraPalette.light,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('3D Handshapes, NMM Detection, PracticeFeedback & Offline Firebase', () {
    test('Vocabularies use distinct 3D BISINDO poses and kinematics', () {
      final halo = BisindoChoreographies.forWord(BisindoCurriculum.findById('halo'));
      final maaf = BisindoChoreographies.forWord(BisindoCurriculum.findById('maaf'));
      final tolong = BisindoChoreographies.forWord(BisindoCurriculum.findById('tolong'));

      expect(halo.primaryPose, HandPoseType.openPalm);
      expect(halo.handsRequired, 1);
      expect(maaf.primaryPose, HandPoseType.fist);
      expect(tolong.handsRequired, 2);

      final handsTolong = Hand3DKinematics.sampleChoreography(tolong, 0.5);
      expect(handsTolong.length, 2);
      expect(handsTolong[0].length, 21);
      expect(handsTolong[1].length, 21);
    });

    testWidgets('Hand3DMeshPainter paints 3D volumetric hands and pose without errors',
        (tester) async {
      final tolong = BisindoChoreographies.forWord(BisindoCurriculum.findById('tolong'));
      final hands3D = Hand3DKinematics.sampleChoreography(tolong, 0.5);

      await tester.pumpWidget(
        MaterialApp(
          theme: IsyaraTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 360,
                child: CustomPaint(
                  painter: Hand3DMeshPainter(
                    hands: hands3D,
                    pose2D: const [
                      Offset(0.5, 0.25),
                      Offset(0.35, 0.45),
                      Offset(0.65, 0.45),
                      Offset(0.28, 0.62),
                      Offset(0.72, 0.62),
                    ],
                    palette: IsyaraPalette.light,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    test('NmmSignal classifies eyebrow raise as question and head yaw as negation',
        () {
      const questionSig = NmmSignal(
        browInnerUp: 0.45,
        browOuterUp: 0.40,
        confidence: 0.9,
      );
      expect(questionSig.classify(), NmmMarker.question);

      const negationSig = NmmSignal(
        headYaw: 16.0,
        confidence: 0.9,
      );
      expect(negationSig.classify(), NmmMarker.negation);
    });

    test('SignRecognitionService provides actionable PracticeFeedback diagnostics',
        () {
      final service = SignRecognitionService();

      final noHandFeedback = service.evaluatePracticeFrame(
        target: BisindoCurriculum.findById('halo'),
        frame: LandmarkFrame(
          features144: List<double>.filled(144, 0.0),
          hands3D: const [],
          nmmSignal: const NmmSignal(),
          timestampMs: 100,
        ),
      );
      expect(noHandFeedback.diagnosticHint, 'Posisikan tangan di depan kamera');

      final oneHand = Hand3DKinematics.buildHand(
        pose: HandPoseType.fist,
        wristAnchor: const Offset(0.5, 0.58),
      );
      final twoHandMissingFeedback = service.evaluatePracticeFrame(
        target: BisindoCurriculum.findById('tolong'),
        frame: LandmarkFrame(
          features144: List<double>.filled(144, 0.0),
          hands3D: [oneHand],
          nmmSignal: const NmmSignal(confidence: 0.9),
          timestampMs: 200,
        ),
      );
      expect(twoHandMissingFeedback.diagnosticHint, 'Gunakan 2 tangan (1/2)');

      final openRightHand = Hand3DKinematics.buildHand(
        pose: HandPoseType.openPalm,
        wristAnchor: const Offset(0.62, 0.62),
        isRightHand: true,
      );
      final openLeftHand = Hand3DKinematics.buildHand(
        pose: HandPoseType.openPalm,
        wristAnchor: const Offset(0.38, 0.62),
        isRightHand: false,
      );
      final missingNmmFeedback = service.evaluatePracticeFrame(
        target: BisindoCurriculum.findById('apa'),
        frame: LandmarkFrame(
          features144: List<double>.filled(144, 0.0),
          hands3D: [openRightHand, openLeftHand],
          nmmSignal: const NmmSignal(confidence: 0.9),
          timestampMs: 300,
        ),
      );
      expect(
        missingNmmFeedback.diagnosticHint,
        'Angkat sedikit alis (ekspresi tanya)',
      );
    });

    test('AppState with FirebaseSyncService works seamlessly offline in tests',
        () async {
      final appState = AppState(
        storage: LocalStorageService(),
        firebaseSync: FirebaseSyncService(),
      );
      await appState.init();
      expect(appState.isFirebaseConnected, isFalse);

      final err = await appState.register(
        name: 'Tes Firebase',
        username: 'tesfirebase',
        password: 'password123',
      );
      expect(err, isNull);
      await appState.completeLesson('halo', 15);
      expect(appState.xp, 15);
      expect(appState.streak, 1);
    });
  });
}
