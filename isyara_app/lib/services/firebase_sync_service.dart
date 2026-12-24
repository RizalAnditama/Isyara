import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class CloudUserProfile {
  final String uid;
  final String name;
  final String username;
  final String email;
  final String authProvider;
  final bool profileCompleted;
  final int xp;
  final int streak;
  final Set<String> completedWordIds;
  final Set<String> activePracticeDates;

  const CloudUserProfile({
    required this.uid,
    required this.name,
    required this.username,
    required this.email,
    required this.authProvider,
    required this.profileCompleted,
    required this.xp,
    required this.streak,
    required this.completedWordIds,
    required this.activePracticeDates,
  });

  bool get isComplete =>
      profileCompleted && name.trim().isNotEmpty && username.trim().length >= 3;
}

class CloudLeaderboardMember {
  final String uid;
  final String name;
  final String username;
  final int xp;
  final int streak;
  final String leagueName;
  final String signSystemId;
  final String countryCode;
  final String cohortTag;

  const CloudLeaderboardMember({
    required this.uid,
    required this.name,
    required this.username,
    required this.xp,
    required this.streak,
    required this.leagueName,
    this.signSystemId = '',
    this.countryCode = '',
    this.cohortTag = '',
  });

  factory CloudLeaderboardMember.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? const {};
    return CloudLeaderboardMember(
      uid: doc.id,
      name: (data['name'] as String? ?? 'Pembelajar').trim(),
      username: (data['username'] as String? ?? '').trim(),
      xp: (data['xp'] as num?)?.toInt() ?? 0,
      streak: (data['streak'] as num?)?.toInt() ?? 0,
      leagueName: (data['leagueName'] as String? ?? 'Perunggu').trim(),
      signSystemId: (data['signSystemId'] as String? ?? '').trim(),
      countryCode: (data['countryCode'] as String? ?? '').trim(),
      cohortTag: (data['cohortTag'] as String? ?? '').trim(),
    );
  }
}

class GoogleSignInFlowResult {
  final User? user;
  final String? errorMessage;
  final bool cancelled;

  const GoogleSignInFlowResult({
    this.user,
    this.errorMessage,
    this.cancelled = false,
  });
}

class CloudLoginResult {
  final String? errorMessage;
  final CloudUserProfile? profile;

  const CloudLoginResult({this.errorMessage, this.profile});
}

/// Offline-first Firebase Auth (Username, Email, Google Sign-In) & Cloud Firestore sync bridge.
class FirebaseSyncService {
  static const String _webClientId =
      '357425120744-svmgc7guc2gmf9oun2vql5n1bsatekci.apps.googleusercontent.com';

  bool _enabled = false;
  bool _googleInitialized = false;
  FirebaseAuth? _auth;
  FirebaseFirestore? _db;

  bool get isEnabled => _enabled;
  String? get currentUid => _auth?.currentUser?.uid;
  User? get currentFirebaseUser => _auth?.currentUser;

  static String _fallbackEmailForUsername(String username) {
    final clean =
        username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_.]'), '_');
    return '$clean@users.isyara.app';
  }

  /// Firebase requires >= 6 char passwords while local accounts allow >= 4 chars.
  static String _authPassword(String password) {
    if (password.length >= 6) return password;
    return '${password}__isyara';
  }

  Future<bool> init() async {
    if (_enabled) return true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _auth = FirebaseAuth.instance;
      _db = FirebaseFirestore.instance;
      if (!kIsWeb && !_googleInitialized) {
        try {
          await GoogleSignIn.instance.initialize(
            serverClientId: _webClientId,
          );
          _googleInitialized = true;
        } catch (e) {
          debugPrint('GoogleSignIn initialize deferred: $e');
        }
      }
      _enabled = true;
      return true;
    } catch (e) {
      debugPrint('Firebase running in offline-local mode: $e');
      _enabled = false;
      _auth = null;
      _db = null;
      return false;
    }
  }

  Future<bool> isUsernameAvailable(String username) async {
    if (!_enabled || _db == null) return true;
    final clean = username.trim().toLowerCase();
    if (clean.length < 3) return false;
    try {
      final doc = await _db!.collection('usernames').doc(clean).get();
      return !doc.exists;
    } catch (_) {
      return true;
    }
  }

  Future<String?> resolveEmailForUsername(String username) async {
    if (!_enabled || _db == null) return null;
    final clean = username.trim().toLowerCase().replaceAll('@', '');
    if (clean.isEmpty) return null;
    try {
      final doc = await _db!.collection('usernames').doc(clean).get();
      if (!doc.exists) return null;
      final data = doc.data();
      final authEmail = (data?['authEmail'] as String? ?? '').trim();
      return authEmail.isNotEmpty ? authEmail : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> registerUser({
    required String name,
    required String username,
    String email = '',
    required String password,
    int xp = 0,
    int streak = 0,
    Set<String> completedWordIds = const {},
    Set<String> activePracticeDates = const {},
    String leagueName = 'Perunggu',
  }) async {
    if (!_enabled || _auth == null || _db == null) return null;
    final cleanUser = username.trim().toLowerCase();
    final cleanEmail = email.trim().toLowerCase();
    final authEmail =
        cleanEmail.isNotEmpty ? cleanEmail : _fallbackEmailForUsername(cleanUser);

    try {
      final available = await isUsernameAvailable(cleanUser);
      if (!available) {
        return '__ALREADY_EXISTS__';
      }

      final cred = await _auth!.createUserWithEmailAndPassword(
        email: authEmail,
        password: _authPassword(password),
      );
      await cred.user?.updateDisplayName(name);
      final uid = cred.user?.uid;
      if (uid != null) {
        await _reserveUsername(uid: uid, username: cleanUser, authEmail: authEmail);
        await syncUserProgress(
          uid: uid,
          name: name,
          username: cleanUser,
          email: cleanEmail.isNotEmpty ? cleanEmail : authEmail,
          authProvider: 'email',
          profileCompleted: true,
          xp: xp,
          streak: streak,
          completedWordIds: completedWordIds,
          activePracticeDates: activePracticeDates,
          leagueName: leagueName,
        );
      }
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return '__ALREADY_EXISTS__';
      }
      if (e.code == 'invalid-email') {
        return 'Format email tidak valid.';
      }
      if (e.code == 'network-request-failed') {
        return null; // allow offline fallback
      }
      debugPrint('Firebase register error (${e.code}): ${e.message}');
      return e.message ?? 'Gagal mendaftar di server.';
    } catch (e) {
      debugPrint('Firebase register exception: $e');
      return null;
    }
  }

  Future<CloudLoginResult> loginWithIdentifier({
    required String identifier,
    required String password,
    String? fallbackLocalEmail,
  }) async {
    if (!_enabled || _auth == null) {
      return const CloudLoginResult();
    }
    final cleanId = identifier.trim().toLowerCase();
    String targetEmail;
    if (cleanId.contains('@')) {
      targetEmail = cleanId;
    } else {
      final cleanUser = cleanId.replaceAll('@', '');
      final lookedUp = await resolveEmailForUsername(cleanUser);
      targetEmail = lookedUp ??
          (fallbackLocalEmail != null && fallbackLocalEmail.isNotEmpty
              ? fallbackLocalEmail
              : _fallbackEmailForUsername(cleanUser));
    }

    try {
      await _auth!.signInWithEmailAndPassword(
        email: targetEmail,
        password: _authPassword(password),
      );
      final profile = await fetchCurrentUserProfile();
      return CloudLoginResult(profile: profile);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        return const CloudLoginResult(
          errorMessage: 'Email/username atau kata sandi salah.',
        );
      }
      if (e.code == 'user-not-found') {
        return const CloudLoginResult(
          errorMessage: 'Akun tidak ditemukan.',
        );
      }
      if (e.code == 'network-request-failed') {
        return const CloudLoginResult(); // fallback cleanly to local if offline
      }
      return CloudLoginResult(
        errorMessage: e.message ?? 'Gagal masuk ke akun.',
      );
    } catch (e) {
      debugPrint('Firebase login error: $e');
      return const CloudLoginResult();
    }
  }

  Future<GoogleSignInFlowResult> signInWithGoogle() async {
    if (!_enabled || _auth == null) {
      return const GoogleSignInFlowResult(
        errorMessage: 'Firebase belum siap di perangkat ini.',
      );
    }
    try {
      UserCredential cred;
      if (kIsWeb) {
        cred = await _auth!.signInWithPopup(GoogleAuthProvider());
      } else {
        if (!_googleInitialized) {
          await GoogleSignIn.instance.initialize(
            serverClientId: _webClientId,
          );
          _googleInitialized = true;
        }
        final GoogleSignInAccount googleUser =
            await GoogleSignIn.instance.authenticate();
        final GoogleSignInAuthentication googleAuth = googleUser.authentication;
        if (googleAuth.idToken == null) {
          return const GoogleSignInFlowResult(
            errorMessage: 'Token Google Sign-In tidak ditemukan.',
          );
        }
        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );
        cred = await _auth!.signInWithCredential(credential);
      }

      final user = cred.user;
      if (user != null) {
        final existing = await fetchCurrentUserProfile();
        if (existing == null && _db != null) {
          // Record incomplete Google session marker in Firestore so incomplete
          // profile persists cleanly across app closes or cache clears.
          try {
            await _db!.collection('users').doc(user.uid).set({
              'uid': user.uid,
              'name': (user.displayName ?? '').trim(),
              'username': '',
              'email': (user.email ?? '').trim().toLowerCase(),
              'authProvider': 'google',
              'profileCompleted': false,
              'xp': 0,
              'streak': 0,
              'completedWordIds': <String>[],
              'activePracticeDates': <String>[],
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          } catch (e) {
            debugPrint('Pending Google marker write skipped: $e');
          }
        }
      }
      return GoogleSignInFlowResult(user: user);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return const GoogleSignInFlowResult(cancelled: true);
      }
      return GoogleSignInFlowResult(
        errorMessage: 'Google Sign-In gagal (${e.code.name}).',
      );
    } catch (e) {
      debugPrint('Google Sign-In error: $e');
      return const GoogleSignInFlowResult(
        errorMessage: 'Gagal masuk dengan Google. Periksa koneksi internet.',
      );
    }
  }

  Future<String?> completeGoogleProfile({
    required String name,
    required String username,
    int xp = 0,
    int streak = 0,
    Set<String> completedWordIds = const {},
    Set<String> activePracticeDates = const {},
    String leagueName = 'Perunggu',
  }) async {
    if (!_enabled || _auth == null || _db == null) {
      return 'Layanan Firebase tidak aktif.';
    }
    final user = _auth!.currentUser;
    if (user == null) {
      return 'Sesi Google berakhir. Silakan masuk ulang.';
    }
    final cleanName = name.trim();
    final cleanUser = username.trim().toLowerCase().replaceAll('@', '');
    final authEmail = (user.email ?? '').trim().toLowerCase().isNotEmpty
        ? user.email!.trim().toLowerCase()
        : _fallbackEmailForUsername(cleanUser);

    try {
      final available = await isUsernameAvailable(cleanUser);
      if (!available) {
        return 'Username @$cleanUser sudah dipakai.';
      }
      await user.updateDisplayName(cleanName);
      await _reserveUsername(
        uid: user.uid,
        username: cleanUser,
        authEmail: authEmail,
      );
      await syncUserProgress(
        uid: user.uid,
        name: cleanName,
        username: cleanUser,
        email: authEmail,
        authProvider: 'google',
        profileCompleted: true,
        xp: xp,
        streak: streak,
        completedWordIds: completedWordIds,
        activePracticeDates: activePracticeDates,
        leagueName: leagueName,
      );
      return null;
    } catch (e) {
      debugPrint('completeGoogleProfile error: $e');
      return 'Gagal menyimpan profil Google. Coba lagi.';
    }
  }

  Future<void> _reserveUsername({
    required String uid,
    required String username,
    required String authEmail,
  }) async {
    if (_db == null) return;
    try {
      await _db!.collection('usernames').doc(username).set({
        'uid': uid,
        'authEmail': authEmail,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Reserve username skipped: $e');
    }
  }

  Future<void> signOut() async {
    if (!_enabled || _auth == null) return;
    try {
      if (!kIsWeb && _googleInitialized) {
        await GoogleSignIn.instance.signOut();
      }
      await _auth!.signOut();
    } catch (e) {
      debugPrint('Firebase signOut error: $e');
    }
  }

  Future<CloudUserProfile?> fetchCurrentUserProfile() async {
    if (!_enabled || _auth == null || _db == null) return null;
    final uid = _auth!.currentUser?.uid;
    if (uid == null) return null;
    try {
      final snap = await _db!.collection('users').doc(uid).get();
      if (!snap.exists) return null;
      final data = snap.data() ?? const <String, dynamic>{};
      final username = (data['username'] as String? ?? '').trim().toLowerCase();
      final name = (data['name'] as String? ?? '').trim();
      final explicitCompleted = data['profileCompleted'] as bool?;
      final inferredCompleted =
          explicitCompleted ?? (username.length >= 3 && name.isNotEmpty);

      return CloudUserProfile(
        uid: uid,
        name: name,
        username: username,
        email: (data['email'] as String? ?? _auth!.currentUser?.email ?? '')
            .trim()
            .toLowerCase(),
        authProvider: (data['authProvider'] as String? ?? 'email').trim(),
        profileCompleted: inferredCompleted,
        xp: (data['xp'] as num?)?.toInt() ?? 0,
        streak: (data['streak'] as num?)?.toInt() ?? 0,
        completedWordIds:
            ((data['completedWordIds'] as List<dynamic>?) ?? const [])
                .map((e) => e.toString())
                .toSet(),
        activePracticeDates:
            ((data['activePracticeDates'] as List<dynamic>?) ?? const [])
                .map((e) => e.toString())
                .toSet(),
      );
    } catch (e) {
      debugPrint('Firebase fetchCurrentUserProfile failed: $e');
      return null;
    }
  }

  Future<void> syncUserProgress({
    String? uid,
    required String name,
    required String username,
    String email = '',
    String authProvider = 'email',
    bool profileCompleted = true,
    required int xp,
    required int streak,
    required Set<String> completedWordIds,
    required Set<String> activePracticeDates,
    required String leagueName,
    String? signSystemId,
    String? countryCode,
    String? cohortTag,
  }) async {
    if (!_enabled || _auth == null || _db == null) return;
    final resolvedUid = uid ?? _auth!.currentUser?.uid;
    if (resolvedUid == null || resolvedUid.isEmpty) return;

    final safeUser = username.trim().toLowerCase();
    final safeName = name.trim();
    final safeLeague = const {'Perunggu', 'Perak', 'Emas'}.contains(leagueName)
        ? leagueName
        : 'Perunggu';
    final safeSignSystem = (signSystemId ?? '').trim().toLowerCase();
    final safeCountry = (countryCode ?? '').trim().toUpperCase();
    final safeCohort = (cohortTag ?? '').trim();

    try {
      final batch = _db!.batch();
      final userRef = _db!.collection('users').doc(resolvedUid);
      final userPayload = <String, dynamic>{
        'uid': resolvedUid,
        'name': safeName,
        'username': safeUser,
        'email': email.trim().toLowerCase(),
        'authProvider': const {'email', 'google', 'local'}.contains(authProvider)
            ? authProvider
            : 'email',
        'profileCompleted': profileCompleted,
        'xp': xp.clamp(0, 1000000),
        'streak': streak.clamp(0, 36500),
        'completedWordIds': completedWordIds.take(500).toList(),
        'activePracticeDates': activePracticeDates.take(3650).toList(),
        if (safeSignSystem.length >= 2 && safeSignSystem.length <= 24)
          'signSystemId': safeSignSystem,
        if (safeCountry.length >= 2 && safeCountry.length <= 8)
          'countryCode': safeCountry,
        if (safeCohort.isNotEmpty && safeCohort.length <= 32)
          'cohortTag': safeCohort,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      batch.set(userRef, userPayload, SetOptions(merge: true));

      if (profileCompleted && safeUser.length >= 3 && safeName.isNotEmpty) {
        final leaderboardRef = _db!.collection('leaderboard').doc(resolvedUid);
        batch.set(
          leaderboardRef,
          {
            'uid': resolvedUid,
            'name': safeName,
            'username': safeUser,
            'xp': xp.clamp(0, 1000000),
            'streak': streak.clamp(0, 36500),
            'leagueName': safeLeague,
            if (safeSignSystem.length >= 2 && safeSignSystem.length <= 24)
              'signSystemId': safeSignSystem,
            if (safeCountry.length >= 2 && safeCountry.length <= 8)
              'countryCode': safeCountry,
            if (safeCohort.isNotEmpty && safeCohort.length <= 32)
              'cohortTag': safeCohort,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }

      await batch.commit();
    } catch (e) {
      debugPrint('Firebase syncUserProgress failed: $e');
    }
  }

  Stream<List<CloudLeaderboardMember>> watchLeaderboard({
    int limit = 25,
    String? signSystemId,
    String? cohortTag,
  }) {
    if (!_enabled || _db == null || _auth?.currentUser == null) {
      return Stream.value(const []);
    }
    Query<Map<String, dynamic>> query = _db!.collection('leaderboard');
    final cleanSys = signSystemId?.trim().toLowerCase() ?? '';
    final cleanCohort = cohortTag?.trim() ?? '';
    if (cleanSys.isNotEmpty) {
      query = query.where('signSystemId', isEqualTo: cleanSys);
    } else if (cleanCohort.isNotEmpty) {
      query = query.where('cohortTag', isEqualTo: cleanCohort);
    }
    return query
        .orderBy('xp', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(CloudLeaderboardMember.fromFirestore)
              .toList(growable: false),
        );
  }
}
