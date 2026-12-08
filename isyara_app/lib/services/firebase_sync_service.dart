import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class CloudUserSnapshot {
  final int xp;
  final int streak;
  final Set<String> completedWordIds;
  final Set<String> activePracticeDates;

  const CloudUserSnapshot({
    required this.xp,
    required this.streak,
    required this.completedWordIds,
    required this.activePracticeDates,
  });
}

class CloudLeaderboardMember {
  final String uid;
  final String name;
  final String username;
  final int xp;
  final int streak;
  final String leagueName;

  const CloudLeaderboardMember({
    required this.uid,
    required this.name,
    required this.username,
    required this.xp,
    required this.streak,
    required this.leagueName,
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
    );
  }
}

/// Offline-first Firebase Auth & Cloud Firestore bridge.
/// Automatically falls back to local-only mode when google-services.json is not yet
/// configured or when running inside headless widget tests.
class FirebaseSyncService {
  bool _enabled = false;
  FirebaseAuth? _auth;
  FirebaseFirestore? _db;

  bool get isEnabled => _enabled;
  String? get currentUid => _auth?.currentUser?.uid;

  static String _emailForUsername(String username) {
    final clean = username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_.]'), '_');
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

  Future<String?> registerUser({
    required String name,
    required String username,
    required String password,
    int xp = 0,
    int streak = 0,
    Set<String> completedWordIds = const {},
    Set<String> activePracticeDates = const {},
    String leagueName = 'Perunggu',
  }) async {
    if (!_enabled || _auth == null) return null;
    try {
      final email = _emailForUsername(username);
      final cred = await _auth!.createUserWithEmailAndPassword(
        email: email,
        password: _authPassword(password),
      );
      await cred.user?.updateDisplayName(name);
      final uid = cred.user?.uid;
      if (uid != null) {
        await syncUserProgress(
          uid: uid,
          name: name,
          username: username,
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
        return 'Username sudah terdaftar di server.';
      }
      if (e.code == 'network-request-failed') {
        return null; // allow offline fallback
      }
      debugPrint('Firebase register skipped (${e.code}): ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Firebase register error: $e');
      return null;
    }
  }

  Future<String?> loginUser({
    required String name,
    required String username,
    required String password,
  }) async {
    if (!_enabled || _auth == null) return null;
    try {
      final email = _emailForUsername(username);
      await _auth!.signInWithEmailAndPassword(
        email: email,
        password: _authPassword(password),
      );
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        return 'Kata sandi salah.';
      }
      if (e.code == 'user-not-found') {
        // Migrate existing local-only account into Firebase seamlessly on sign-in
        return registerUser(
          name: name,
          username: username,
          password: password,
        );
      }
      debugPrint('Firebase login fallback (${e.code}): ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Firebase login error: $e');
      return null;
    }
  }

  Future<void> signOut() async {
    if (!_enabled || _auth == null) return;
    try {
      await _auth!.signOut();
    } catch (e) {
      debugPrint('Firebase signOut error: $e');
    }
  }

  Future<CloudUserSnapshot?> fetchCurrentUserProgress() async {
    if (!_enabled || _auth == null || _db == null) return null;
    final uid = _auth!.currentUser?.uid;
    if (uid == null) return null;
    try {
      final snap = await _db!.collection('users').doc(uid).get();
      if (!snap.exists) return null;
      final data = snap.data() ?? const <String, dynamic>{};
      return CloudUserSnapshot(
        xp: (data['xp'] as num?)?.toInt() ?? 0,
        streak: (data['streak'] as num?)?.toInt() ?? 0,
        completedWordIds: ((data['completedWordIds'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toSet(),
        activePracticeDates:
            ((data['activePracticeDates'] as List<dynamic>?) ?? const [])
                .map((e) => e.toString())
                .toSet(),
      );
    } catch (e) {
      debugPrint('Firebase fetchCurrentUserProgress failed: $e');
      return null;
    }
  }

  Future<void> syncUserProgress({
    String? uid,
    required String name,
    required String username,
    required int xp,
    required int streak,
    required Set<String> completedWordIds,
    required Set<String> activePracticeDates,
    required String leagueName,
  }) async {
    if (!_enabled || _auth == null || _db == null) return;
    final resolvedUid = uid ?? _auth!.currentUser?.uid;
    if (resolvedUid == null || resolvedUid.isEmpty) return;

    final safeName = name.trim().isEmpty ? username : name.trim();
    final safeUser = username.trim().toLowerCase();
    final safeLeague =
        const {'Perunggu', 'Perak', 'Emas'}.contains(leagueName) ? leagueName : 'Perunggu';

    try {
      final batch = _db!.batch();
      final userRef = _db!.collection('users').doc(resolvedUid);
      final leaderboardRef = _db!.collection('leaderboard').doc(resolvedUid);

      batch.set(
        userRef,
        {
          'uid': resolvedUid,
          'name': safeName,
          'username': safeUser,
          'xp': xp.clamp(0, 1000000),
          'streak': streak.clamp(0, 36500),
          'completedWordIds': completedWordIds.take(500).toList(),
          'activePracticeDates': activePracticeDates.take(3650).toList(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      batch.set(
        leaderboardRef,
        {
          'uid': resolvedUid,
          'name': safeName,
          'username': safeUser,
          'xp': xp.clamp(0, 1000000),
          'streak': streak.clamp(0, 36500),
          'leagueName': safeLeague,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      await batch.commit();
    } catch (e) {
      debugPrint('Firebase syncUserProgress failed: $e');
    }
  }

  Stream<List<CloudLeaderboardMember>> watchLeaderboard({int limit = 25}) {
    if (!_enabled || _db == null || _auth?.currentUser == null) {
      return Stream.value(const []);
    }
    return _db!
        .collection('leaderboard')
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
