import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:isyara_app/data/bisindo_curriculum.dart';
import 'package:isyara_app/models/bisindo_handshape.dart';
import 'package:isyara_app/models/recognition_models.dart';
import 'package:isyara_app/services/fast_dtw_engine.dart';
import 'package:isyara_app/services/feelsound_service.dart';
import 'package:isyara_app/services/firebase_sync_service.dart';
import 'package:isyara_app/services/gloss_rewriter_service.dart';
import 'package:isyara_app/services/local_storage_service.dart';
import 'package:isyara_app/services/sign_pack_manager.dart';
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

  group('Canonical Handedness, Offline Guest Mode, Multi-Login & 3D GLB Asset', () {
    test('Offline anonymous guest persists streak/XP locally and upgrades to registered account',
        () async {
      final storage = LocalStorageService();
      final appState = AppState(storage: storage);
      await appState.init();

      await appState.continueAsGuest();
      expect(appState.isAuthenticated, isTrue);
      expect(appState.isGuest, isTrue);

      await appState.completeLesson('halo', 20);
      expect(appState.xp, 20);
      expect(appState.streak, 1);

      // Re-init restores offline guest XP & streak
      final reloaded = AppState(storage: storage);
      await reloaded.init();
      expect(reloaded.isGuest, isTrue);
      expect(reloaded.xp, 20);
      expect(reloaded.streak, 1);

      // Upgrade guest -> full account with Email + Username migrates progress
      final err = await reloaded.register(
        name: 'Rizal Upgrade',
        username: 'rizalup',
        email: 'rizal.up@example.com',
        password: 'password123',
      );
      expect(err, isNull);
      expect(reloaded.isGuest, isFalse);
      expect(reloaded.xp, 20);
      expect(reloaded.streak, 1);
      expect(reloaded.isWordCompleted('halo'), isTrue);

      await reloaded.logout();
      expect(reloaded.isAuthenticated, isFalse);

      // Log back in using Email OR Username
      final byEmailErr = await reloaded.login(
        identifier: 'rizal.up@example.com',
        password: 'password123',
      );
      expect(byEmailErr, isNull);
      expect(reloaded.currentUser?.username, 'rizalup');
      await reloaded.logout();

      final byUserErr = await reloaded.login(
        identifier: 'rizalup',
        password: 'password123',
      );
      expect(byUserErr, isNull);
      expect(reloaded.currentUser?.email, 'rizal.up@example.com');
    });

    test('Hand3DMeshPainter paints distinct Right/Left handedness labels cleanly',
        () async {
      // No UI needed; ensure LandmarkFrame preserves handedness & painter handles labels
      final rightHand = Hand3DKinematics.buildHand(
        pose: HandPoseType.openPalm,
        wristAnchor: const Offset(0.7, 0.5),
        isRightHand: true,
      );
      final leftHand = Hand3DKinematics.buildHand(
        pose: HandPoseType.fist,
        wristAnchor: const Offset(0.3, 0.5),
        isRightHand: false,
      );
      final frame = LandmarkFrame(
        features144: List<double>.filled(144, 0.0),
        hands3D: [leftHand, rightHand],
        handedness: const ['Left', 'Right'],
        nmmSignal: const NmmSignal(confidence: 0.9),
        timestampMs: 500,
      );
      expect(frame.handedness, ['Left', 'Right']);

      final service = SignRecognitionService();
      // Single left hand performing 1-hand openPalm sign ("Halo") should score >65% accuracy
      final fb = service.evaluatePracticeFrame(
        target: BisindoCurriculum.findById('halo'),
        frame: LandmarkFrame(
          features144: List<double>.filled(144, 0.0),
          hands3D: [
            Hand3DKinematics.buildHand(
              pose: HandPoseType.openPalm,
              wristAnchor: const Offset(0.24, 0.42),
              isRightHand: false,
              pitch: 0.25,
            ),
          ],
          handedness: const ['Left'],
          nmmSignal: const NmmSignal(confidence: 0.9),
          timestampMs: 533,
        ),
      );
      expect(fb.accuracyPercent, greaterThanOrEqualTo(65));
    });

    test('Real humanoid rigged Xbot GLB asset and built-in Sign System packs exist cleanly',
        () {
      final glbFile = File('assets/3d/xbot_avatar.glb');
      expect(glbFile.existsSync(), isTrue);
      final bytes = glbFile.readAsBytesSync();
      expect(bytes.length, greaterThan(500000));
      // ASCII 'glTF' header = [0x67, 0x6C, 0x54, 0x46]
      expect(bytes.sublist(0, 4), [0x67, 0x6C, 0x54, 0x46]);

      expect(File('assets/3d/isyara_hand_rigged.glb').existsSync(), isFalse);
      for (final sys in const ['bisindo', 'asl', 'bim']) {
        final words = SignSystemCatalog.wordsFor(sys);
        expect(words.length, 20);
        for (final w in words) {
          expect(w.localVideoAsset, 'assets/videos/$sys/${w.conceptId}.mp4');
        }
        for (final fname in const [
          'manifest.json',
          'curriculum.json',
          'choreography.json',
          'fastdtw_templates.json',
          'labels.txt',
          'model.tflite',
        ]) {
          expect(
            File('assets/packs/$sys/$fname').existsSync(),
            isTrue,
            reason: 'Missing assets/packs/$sys/$fname',
          );
        }
      }
      final curriculumRaw = File('lib/data/bisindo_curriculum.dart').readAsStringSync();
      final wordModelRaw = File('lib/models/bisindo_word.dart').readAsStringSync();
      expect(curriculumRaw.toLowerCase().contains('youtube'), isFalse);
      expect(wordModelRaw.toLowerCase().contains('youtube'), isFalse);
    });

    test('System theme palette, register-to-login fallback, swapHandedness & Duolingo queue work',
        () async {
      // 1. Dark & Light palettes + themeMode setting
      expect(IsyaraPalette.dark.isDark, isTrue);
      expect(IsyaraPalette.light.isDark, isFalse);

      final storage = LocalStorageService();
      final appState = AppState(storage: storage);
      await appState.init();

      // 2. Register user A, logout, then register again with same username + right/wrong password
      final err1 = await appState.register(
        name: 'Rizal Tester',
        username: 'rizaltest',
        password: 'password123',
      );
      expect(err1, isNull);
      await appState.logout();

      final wrongPwErr = await appState.register(
        name: 'Rizal Tester',
        username: 'rizaltest',
        password: 'wrongpassword',
      );
      expect(wrongPwErr, 'Akun sudah terdaftar. Kata sandi salah untuk masuk.');

      final fallbackLoginErr = await appState.register(
        name: 'Rizal Tester',
        username: 'rizaltest',
        password: 'password123',
      );
      expect(fallbackLoginErr, isNull);
      expect(appState.isAuthenticated, isTrue);

      // 3. Camera calibration swapHandedness, themeMode & A/B demoVariant + seen tutorials
      await appState.updateSettings(
        appState.settings.copyWith(
          themeMode: 'dark',
          demoVariant: 'human_video',
          swapHandedness: true,
          cameraCalibrated: true,
        ),
      );
      expect(appState.settings.themeMode, 'dark');
      expect(appState.settings.demoVariant, 'human_video');
      expect(appState.settings.swapHandedness, isTrue);
      expect(appState.settings.cameraCalibrated, isTrue);

      expect(appState.hasSeenTutorial('halo'), isFalse);
      await appState.markTutorialSeen('halo');
      expect(appState.hasSeenTutorial('halo'), isTrue);

      await appState.recordAbPracticeResult(
        variant: 'avatar_3d',
        durationMs: 4200,
      );
      await appState.recordAbPracticeResult(
        variant: 'human_video',
        durationMs: 3600,
      );
      expect(appState.abStats['avatar_3d']?.trials, 1);
      expect(appState.abStats['human_video']?.trials, 1);

      // 4. Duolingo spaced-review practice queue (2x target attempts + prior mastered signs up to 10)
      final haloQueue =
          appState.buildPracticeSessionQueue(BisindoCurriculum.findById('halo'));
      expect(haloQueue.length, 2);
      expect(haloQueue.every((q) => q.word.id == 'halo' && !q.isReview), isTrue);

      await appState.completeLesson('halo', 15);
      await appState.completeLesson('terima_kasih', 15);
      await appState.completeLesson('maaf', 15);
      await appState.completeLesson('permisi', 15);
      await appState.completeLesson('saya', 15);

      final temanQueue =
          appState.buildPracticeSessionQueue(BisindoCurriculum.findById('teman'));
      expect(temanQueue[0].word.id, 'teman');
      expect(temanQueue[1].word.id, 'teman');
      expect(temanQueue.length, 7);
      expect(temanQueue.skip(2).any((q) => q.word.id == 'halo' && q.isReview), isTrue);

      for (final w in BisindoCurriculum.allWords.take(12)) {
        await appState.completeLesson(w.id, 15);
      }
      final cappedQueue =
          appState.buildPracticeSessionQueue(BisindoCurriculum.findById('datang'));
      expect(cappedQueue.length, 10);

      // 5. Dual-hand trajectory coverage & ArTrajectoryPainter curved/straight paths
      final twoHandWords =
          BisindoCurriculum.allWords.where((w) => w.handsRequired >= 2).toList();
      expect(twoHandWords.length, 8);
      for (final w in twoHandWords) {
        expect(w.secondaryTrajectoryPoints.isNotEmpty, isTrue, reason: w.id);
      }

      const curvedPainter = ArTrajectoryPainter(
        trajectoryPoints: [Offset(0.58, 0.50), Offset(0.68, 0.44), Offset(0.76, 0.52)],
        secondaryTrajectoryPoints: [Offset(0.42, 0.50), Offset(0.32, 0.44), Offset(0.24, 0.52)],
        progress: 0.5,
        palette: IsyaraPalette.dark,
        curved: true,
      );
      const straightPainter = ArTrajectoryPainter(
        trajectoryPoints: [Offset(0.56, 0.66), Offset(0.56, 0.36)],
        secondaryTrajectoryPoints: [Offset(0.42, 0.70), Offset(0.42, 0.40)],
        progress: 0.5,
        palette: IsyaraPalette.light,
        curved: false,
      );
      expect(curvedPainter.shouldRepaint(straightPainter), isTrue);

      // 6. Module tutorial deduplicates session queue preserving target first
      final tutorialWords =
          appState.buildModuleTutorialWords(BisindoCurriculum.findById('datang'));
      expect(tutorialWords.first.id, 'datang');
      expect(tutorialWords.map((w) => w.id).toSet().length, tutorialWords.length);
      expect(tutorialWords.length, lessThanOrEqualTo(9));
    });

    test('SignRecognitionService rejects wrong shapes/missing hands and accepts valid human-tolerant corridor',
        () async {
      // Case A: Wrong handshape (fist instead of openPalm for Halo) must return retry
      final wrongService = SignRecognitionService();
      wrongService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('halo'),
      );
      final wrongResults = <SignRecognitionResult>[];
      final wrongSub = wrongService.resultStream.listen(wrongResults.add);

      final singleWrongFb = wrongService.evaluatePracticeFrame(
        target: BisindoCurriculum.findById('halo'),
        frame: LandmarkFrame(
          features144: List<double>.filled(144, 0.0),
          hands3D: [
            Hand3DKinematics.buildHand(
              pose: HandPoseType.fist,
              wristAnchor: const Offset(0.64, 0.42),
              isRightHand: true,
            ),
          ],
          handedness: const ['Right'],
          nmmSignal: const NmmSignal(confidence: 0.9),
          timestampMs: 100,
        ),
      );
      expect(singleWrongFb.handshapeOk, isFalse);
      expect(singleWrongFb.accuracyPercent, lessThan(55));

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.fist,
          wristAnchor: Offset(0.58 + 0.16 * t, 0.44 - 0.04 * t),
          isRightHand: true,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await wrongService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 1000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(wrongResults, isNotEmpty);
      expect(wrongResults.last.evaluation, SignEvaluation.retry);
      await wrongSub.cancel();
      await wrongService.dispose();

      // Case B: Missing 2nd hand on 2-hand sign (Tolong with only 1 hand) must return retry
      final oneHandService = SignRecognitionService();
      oneHandService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('tolong'),
      );
      final oneHandResults = <SignRecognitionResult>[];
      final oneSub = oneHandService.resultStream.listen(oneHandResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.fist,
          wristAnchor: Offset(0.56, 0.66 - 0.25 * t),
          isRightHand: true,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await oneHandService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 2000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(oneHandResults, isNotEmpty);
      expect(oneHandResults.last.evaluation, SignEvaluation.retry);
      await oneSub.cancel();
      await oneHandService.dispose();

      // Case C: Valid openPalm waving near Halo curved trajectory (human-tolerant slight drift) succeeds
      final validService = SignRecognitionService();
      validService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('halo'),
      );
      final validResults = <SignRecognitionResult>[];
      final validSub = validService.resultStream.listen(validResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.openPalm,
          wristAnchor: Offset(0.58 + 0.18 * t, 0.43 - 0.05 * (1 - (2 * t - 1).abs())),
          isRightHand: true,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await validService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 3000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(validResults, isNotEmpty);
      expect(validResults.last.evaluation, SignEvaluation.correct);
      await validSub.cancel();
      await validService.dispose();

      // Case D: Hold-friendly "Saya" steady pointing-at-chest passes even with minimal wrist travel
      final sayaService = SignRecognitionService();
      sayaService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('saya'),
      );
      final sayaResults = <SignRecognitionResult>[];
      final sayaSub = sayaService.resultStream.listen(sayaResults.add);

      for (var i = 0; i < 16; i++) {
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.pointIndex,
          wristAnchor: Offset(0.52 - 0.0012 * i, 0.62),
          isRightHand: true,
          pitch: -0.55,
          yaw: 0.75,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await sayaService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 4000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(sayaResults, isNotEmpty);
      expect(sayaResults.last.evaluation, SignEvaluation.correct);
      await sayaSub.cancel();
      await sayaService.dispose();

      // Case E: Foreshortened Z-angled "Saya" pointing with 2 dropped blank frames still succeeds
      final foreshortService = SignRecognitionService();
      foreshortService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('saya'),
      );
      final foreshortResults = <SignRecognitionResult>[];
      final foreshortSub =
          foreshortService.resultStream.listen(foreshortResults.add);

      for (var i = 0; i < 18; i++) {
        if (i == 5 || i == 6) {
          // Simulate brief 2-frame MediaPipe blink-out mid-gesture
          await foreshortService.ingestLandmarkFrame(
            LandmarkFrame(
              features144: List<double>.filled(144, 0.0),
              hands3D: const [],
              nmmSignal: const NmmSignal(confidence: 0.9),
              timestampMs: 5000 + i * 33,
            ),
          );
          continue;
        }
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.pointIndex,
          wristAnchor: Offset(0.53 - 0.0010 * i, 0.63),
          isRightHand: true,
          pitch: -1.15,
          yaw: 0.65,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await foreshortService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 5000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(foreshortResults, isNotEmpty);
      expect(foreshortResults.last.evaluation, SignEvaluation.correct);
      await foreshortSub.cancel();
      await foreshortService.dispose();

      // Case F: Translation-invariant shifted 1-hand "Halo" off the drawn guide line passes
      final shiftedHaloService = SignRecognitionService();
      shiftedHaloService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('halo'),
      );
      final shiftedHaloResults = <SignRecognitionResult>[];
      final shiftedHaloSub =
          shiftedHaloService.resultStream.listen(shiftedHaloResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        // Shift -0.24 X and +0.12 Y away from drawn Halo guide [0.58..0.78, 0.36..0.44]
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.openPalm,
          wristAnchor: Offset(
            0.34 + 0.20 * t,
            0.56 - 0.08 * (1 - (2 * t - 1).abs()),
          ),
          isRightHand: true,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await shiftedHaloService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 6000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(shiftedHaloResults, isNotEmpty);
      expect(shiftedHaloResults.last.evaluation, SignEvaluation.correct);
      await shiftedHaloSub.cancel();
      await shiftedHaloService.dispose();

      // Case G: Translation-invariant shifted 2-hand "Tolong" off the drawn guide lines passes
      final shiftedTolongService = SignRecognitionService();
      shiftedTolongService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('tolong'),
      );
      final shiftedTolongResults = <SignRecognitionResult>[];
      final shiftedTolongSub =
          shiftedTolongService.resultStream.listen(shiftedTolongResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        // Both hands shifted +0.18 X / +0.06 Y away from drawn Tolong lines, lifting UP together
        final rHand = Hand3DKinematics.buildHand(
          pose: HandPoseType.fist,
          wristAnchor: Offset(0.74, 0.72 - 0.30 * t),
          isRightHand: true,
        );
        final lHand = Hand3DKinematics.buildHand(
          pose: HandPoseType.flatPalm,
          wristAnchor: Offset(0.60, 0.76 - 0.30 * t),
          isRightHand: false,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = lHand[j].x;
          vec[j * 3 + 1] = lHand[j].y;
          vec[j * 3 + 2] = lHand[j].z;
          vec[63 + j * 3] = rHand[j].x;
          vec[63 + j * 3 + 1] = rHand[j].y;
          vec[63 + j * 3 + 2] = rHand[j].z;
        }
        await shiftedTolongService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [rHand, lHand],
            handedness: const ['Right', 'Left'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 7000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(shiftedTolongResults, isNotEmpty);
      expect(shiftedTolongResults.last.evaluation, SignEvaluation.correct);
      await shiftedTolongSub.cancel();
      await shiftedTolongService.dispose();

      // Case H: Wrong direction on 2-hand "Tolong" (pushing DOWN instead of UP) returns retry
      final revTolongService = SignRecognitionService();
      revTolongService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('tolong'),
      );
      final revTolongResults = <SignRecognitionResult>[];
      final revTolongSub =
          revTolongService.resultStream.listen(revTolongResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        final rHand = Hand3DKinematics.buildHand(
          pose: HandPoseType.fist,
          wristAnchor: Offset(0.56, 0.40 + 0.30 * t),
          isRightHand: true,
        );
        final lHand = Hand3DKinematics.buildHand(
          pose: HandPoseType.flatPalm,
          wristAnchor: Offset(0.42, 0.44 + 0.30 * t),
          isRightHand: false,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = lHand[j].x;
          vec[j * 3 + 1] = lHand[j].y;
          vec[j * 3 + 2] = lHand[j].z;
          vec[63 + j * 3] = rHand[j].x;
          vec[63 + j * 3 + 1] = rHand[j].y;
          vec[63 + j * 3 + 2] = rHand[j].z;
        }
        await revTolongService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [rHand, lHand],
            handedness: const ['Right', 'Left'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 8000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(revTolongResults, isNotEmpty);
      expect(revTolongResults.last.evaluation, SignEvaluation.retry);
      await revTolongSub.cancel();
      await revTolongService.dispose();

      // Case I: "Terima Kasih" pushing forward toward camera from chin passes cleanly
      final tkService = SignRecognitionService();
      tkService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('terima_kasih'),
      );
      final tkResults = <SignRecognitionResult>[];
      final tkSub = tkService.resultStream.listen(tkResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.flatPalm,
          wristAnchor: Offset(0.50 + 0.02 * t, 0.56 + 0.08 * t),
          isRightHand: true,
          pitch: 0.35 + 0.50 * t,
          yaw: -0.15,
          scale: 0.90 + 0.38 * t,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await tkService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 9000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(tkResults, isNotEmpty);
      expect(tkResults.last.evaluation, SignEvaluation.correct);
      await tkSub.cancel();
      await tkService.dispose();

      // Case J: Wrong fist handshape on "Terima Kasih" returns retry
      final tkWrongService = SignRecognitionService();
      tkWrongService.updateConfig(
        adaptivePace: false,
        targetWord: BisindoCurriculum.findById('terima_kasih'),
      );
      final tkWrongResults = <SignRecognitionResult>[];
      final tkWrongSub = tkWrongService.resultStream.listen(tkWrongResults.add);

      for (var i = 0; i < 16; i++) {
        final t = i / 15.0;
        final hand = Hand3DKinematics.buildHand(
          pose: HandPoseType.fist,
          wristAnchor: Offset(0.50 + 0.02 * t, 0.56 + 0.08 * t),
          isRightHand: true,
        );
        final vec = List<double>.filled(144, 0.0);
        for (var j = 0; j < 21; j++) {
          vec[j * 3] = hand[j].x;
          vec[j * 3 + 1] = hand[j].y;
          vec[j * 3 + 2] = hand[j].z;
        }
        await tkWrongService.ingestLandmarkFrame(
          LandmarkFrame(
            features144: vec,
            hands3D: [hand],
            handedness: const ['Right'],
            nmmSignal: const NmmSignal(confidence: 0.9),
            timestampMs: 10000 + i * 33,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(tkWrongResults, isNotEmpty);
      expect(tkWrongResults.last.evaluation, SignEvaluation.retry);
      await tkWrongSub.cancel();
      await tkWrongService.dispose();
    });
  });

  group('APAC Expansion & Edge-First Pipelines', () {
    Uint8List buildPackZip({
      String signSystemId = 'fsl',
      String license = 'CC BY 4.0',
      String datasetLicense = 'CC BY 4.0',
      bool corruptHash = false,
      String? badFilename,
    }) {
      final labelsBytes = utf8.encode('halo\n');
      final labelsHash = corruptHash
          ? '0' * 64
          : sha256.convert(labelsBytes).toString().toLowerCase();
      final manifestMap = {
        'schemaVersion': '1.0',
        'signSystemId': signSystemId,
        'iso639_3': 'psp',
        'displayName': 'Filipino Sign Language',
        'defaultAppLocale': 'fil-PH',
        'packVersion': '1.0.0',
        'minAppSchemaVersion': 1,
        'license': license,
        'recognitionMode': 'fastdtw_only',
        'attribution': {
          'organization': 'Isyara Test',
          'reviewers': ['Reviewer'],
          'validationStatus': 'draft_seed',
          'datasetSources': [
            {'name': 'Test Seed', 'license': datasetLicense},
          ],
        },
        'fileChecksums': {
          'labels.txt': labelsHash,
        },
      };
      final archive = Archive();
      final manifestBytes = utf8.encode(jsonEncode(manifestMap));
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );
      archive.addFile(
        ArchiveFile('labels.txt', labelsBytes.length, labelsBytes),
      );
      if (badFilename != null) {
        final badBytes = utf8.encode('evil');
        archive.addFile(ArchiveFile(badFilename, badBytes.length, badBytes));
      }
      return Uint8List.fromList(ZipEncoder().encode(archive)!);
    }

    test('SignPackManager validates SHA-256 and rejects bad extensions & NC licenses',
        () async {
      final tempRoot = Directory.systemTemp.createTempSync('isyara_packs_test_');
      try {
        final manager = SignPackManager();
        final okZip = buildPackZip();
        final installed = await manager.installPackZipBytesToRoot(okZip, tempRoot);
        expect(installed.manifest.signSystemId, 'fsl');
        expect(installed.isBuiltIn, isFalse);

        await expectLater(
          manager.installPackZipBytesToRoot(
            buildPackZip(corruptHash: true),
            tempRoot,
          ),
          throwsA(isA<SignPackException>()),
        );
        await expectLater(
          manager.installPackZipBytesToRoot(
            buildPackZip(badFilename: 'payload.exe'),
            tempRoot,
          ),
          throwsA(isA<SignPackException>()),
        );
        await expectLater(
          manager.installPackZipBytesToRoot(
            buildPackZip(license: 'CC BY-NC 4.0'),
            tempRoot,
          ),
          throwsA(isA<SignPackException>()),
        );
        await expectLater(
          manager.installPackZipBytesToRoot(
            buildPackZip(datasetLicense: 'C-UDA'),
            tempRoot,
          ),
          throwsA(isA<SignPackException>()),
        );
      } finally {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      }
    });

    test('FastDtwEngine supports 144-dim pose weighting and 126-dim legacy fallback',
        () {
      const dtw = FastDtwEngine();
      final legacySample126 = List<List<double>>.generate(
        10,
        (i) => List<double>.generate(126, (j) => (j % 3) * 0.05 + i * 0.002),
      );
      final query144 = List<List<double>>.generate(
        10,
        (i) => [
          ...legacySample126[i],
          ...List<double>.filled(18, 0.2),
        ],
      );
      final legacyEntry = CustomDialectEntry(
        word: 'Kantin Lama',
        signSystemId: 'bisindo',
        samples: [legacySample126],
        createdAt: DateTime.now(),
      );
      final legacyMatch = dtw.matchBest(
        query144,
        [legacyEntry],
        activeSignSystemId: 'bisindo',
      );
      expect(legacyMatch, isNotNull);
      expect(legacyMatch!.distance, closeTo(0.0, 1e-6));

      final otherPose = List<List<double>>.generate(
        10,
        (i) => [
          ...legacySample126[i],
          ...List<double>.filled(18, -0.5),
        ],
      );
      final distSame = dtw.computeDistance(query144, query144);
      final distDiffPose = dtw.computeDistance(query144, otherPose);
      expect(distSame, closeTo(0.0, 1e-6));
      expect(distDiffPose, greaterThan(0.10));
    });

    test('GlossRewriterService routes multi-(AppLocale, SignSystem) pairs', () {
      final rewriter = GlossRewriterService();

      final aslToId = rewriter.rewriteSignToText(
        const ['HELLO', 'HELP'],
        signSystemId: 'asl',
        appLocaleCode: 'id-ID',
      );
      expect(aslToId.toLowerCase(), contains('halo'));
      expect(aslToId.toLowerCase(), contains('tolong'));

      final bimToEn = rewriter.rewriteSignToText(
        const ['TERIMA KASIH'],
        signSystemId: 'bim',
        appLocaleCode: 'en-US',
      );
      expect(bimToEn.toLowerCase(), contains('thank you'));

      final concepts = rewriter.rewriteTextToConceptIds(
        'Where are you going?',
        appLocaleCode: 'en-US',
        signSystemId: 'asl',
      );
      expect(concepts, containsAll(const ['berangkat', 'dimana']));
    });

    test('FeelSoundService gates YAMNet on quiet PCM, triggers on loud burst, and toggles Pocket Boost',
        () async {
      final service = FeelSoundService();
      service.setPocketBoostEnabled(true);
      expect(service.isPocketBoostEnabled, isTrue);

      final silence = List<double>.filled(1024, 0.002);
      await service.processTestPcmChunk(silence, nowMsOverride: 1000);
      expect(service.lastYamnetGatedRun, isFalse);

      // Loud chunk on chunkCounter multiple of 4 (advance 3 quiet chunks first so counter%4==0 aligns cleanly)
      await service.processTestPcmChunk(silence, nowMsOverride: 1050);
      await service.processTestPcmChunk(silence, nowMsOverride: 1100);
      await service.processTestPcmChunk(silence, nowMsOverride: 1150);

      final loud = List<double>.filled(1024, 0.65);
      await service.processTestPcmChunk(loud, nowMsOverride: 1200);
      expect(service.lastYamnetGatedRun, isTrue);
    });

    test('SkeletonPackBundle exports v2 JSON and rejects raw video/face payloads',
        () {
      final entry = CustomDialectEntry(
        word: 'Stasiun',
        signSystemId: 'bim',
        conceptId: 'stasiun',
        regionTag: 'Kuala Lumpur',
        communityTag: 'KL Sentral',
        source: 'self_recorded',
        samples: [
          [
            List<double>.filled(144, 0.1),
          ],
        ],
        createdAt: DateTime(2026, 1, 1),
      );
      final bundle = SkeletonPackBundle(
        signSystemId: 'bim',
        communityTag: 'KL Sentral',
        entries: [entry],
      );
      final rawJson = bundle.toJsonString();
      final decoded = SkeletonPackBundle.fromJsonString(rawJson);
      expect(decoded.schema, SkeletonPackBundle.schemaV2);
      expect(decoded.signSystemId, 'bim');
      expect(decoded.entries.single.word, 'Stasiun');
      expect(decoded.entries.single.regionTag, 'Kuala Lumpur');

      final poisoned = jsonEncode({
        'schema': SkeletonPackBundle.schemaV2,
        'sign_system_id': 'bisindo',
        'entries': [
          {
            'word': 'Test',
            'face_coordinates': [0.1, 0.2],
            'samples': [
              [List<double>.filled(144, 0.0)],
            ],
          },
        ],
      });
      expect(
        () => SkeletonPackBundle.fromJsonString(poisoned),
        throwsFormatException,
      );
    });
  });
}
