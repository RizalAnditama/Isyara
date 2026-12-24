import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/bisindo_curriculum.dart';
import '../models/accessibility_settings.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../models/user_profile.dart';
import '../services/firebase_sync_service.dart';
import '../services/local_storage_service.dart';

enum GoogleSignInOutcome { completed, needsProfile, cancelled, failed }

class PracticePromptItem {
  final BisindoWord word;
  final bool isReview;
  final int attemptNumber;
  final int totalAttempts;

  const PracticePromptItem({
    required this.word,
    this.isReview = false,
    this.attemptNumber = 1,
    this.totalAttempts = 1,
  });
}

class AppState extends ChangeNotifier {
  static const String guestUsername = '__guest__';

  final LocalStorageService storage;
  final FirebaseSyncService? firebaseSync;

  UserProfile? _currentUser;
  int _xp = 0;
  int _streak = 0;
  Set<String> _completedWordIds = {};
  Set<String> _seenTutorialWordIds = {};
  Set<String> _activePracticeDates = {};
  Map<String, ({int trials, int totalDurationMs})> _abStats = const {};
  int _selectedUnitIndex = 0;

  bool _needsProfileCompletion = false;
  String _pendingGoogleName = '';
  String _pendingGoogleEmail = '';
  String? _lastAuthError;

  AccessibilitySettings _settings = const AccessibilitySettings();
  List<CustomDialectEntry> _customDialects = [];
  bool _loaded = false;

  AppState({required this.storage, this.firebaseSync});

  bool get isAuthenticated => _currentUser != null;
  bool get isGuest => _currentUser?.isGuest ?? false;
  UserProfile? get currentUser => _currentUser;
  bool get hasAnyRegisteredAccount => storage
      .getAccounts()
      .values
      .any((a) => !a.isGuest && a.username != guestUsername);
  bool get isFirebaseConnected => firebaseSync?.isEnabled ?? false;

  bool get needsProfileCompletion => _needsProfileCompletion;
  String get pendingGoogleDisplayName => _pendingGoogleName;
  String get pendingGoogleEmail => _pendingGoogleEmail;
  String? get lastAuthError => _lastAuthError;

  int get xp => _xp;
  int get streak => _streak;
  Set<String> get completedWordIds => Set.unmodifiable(_completedWordIds);
  Set<String> get seenTutorialWordIds => Set.unmodifiable(_seenTutorialWordIds);
  Map<String, ({int trials, int totalDurationMs})> get abStats => _abStats;
  Set<String> get activePracticeDates => Set.unmodifiable(_activePracticeDates);
  int get selectedUnitIndex => _selectedUnitIndex;

  AccessibilitySettings get settings => _settings;
  List<CustomDialectEntry> get customDialects =>
      List.unmodifiable(_customDialects);
  bool get isLoaded => _loaded;

  int get level => (_xp ~/ 120) + 1;

  String get leagueName {
    if (_xp >= 900) return 'Emas';
    if (_xp >= 400) return 'Perak';
    return 'Perunggu';
  }

  Stream<List<CloudLeaderboardMember>> watchCloudLeaderboard({
    String? signSystemId,
    String? cohortTag,
  }) {
    if (isGuest) return Stream.value(const []);
    return firebaseSync?.watchLeaderboard(
          signSystemId: signSystemId,
          cohortTag: cohortTag,
        ) ??
        Stream.value(const []);
  }

  Future<void> init() async {
    await storage.init();
    await firebaseSync?.init();
    _settings = storage.getSettings();
    _abStats = storage.getAbStats();
    _customDialects = await storage.getCustomDialects();
    _needsProfileCompletion = false;
    _pendingGoogleName = '';
    _pendingGoogleEmail = '';

    // 1. Always verify active Firebase session first (protects Google incomplete
    // profile recovery even if local app cache / SharedPreferences were cleared).
    final fbUser = firebaseSync?.currentFirebaseUser;
    if (firebaseSync?.isEnabled == true && fbUser != null) {
      final cloud = await firebaseSync!.fetchCurrentUserProfile();
      if (cloud == null || !cloud.isComplete) {
        _needsProfileCompletion = true;
        _pendingGoogleName =
            (cloud?.name.isNotEmpty == true ? cloud!.name : fbUser.displayName) ??
                '';
        _pendingGoogleEmail =
            (cloud?.email.isNotEmpty == true ? cloud!.email : fbUser.email) ?? '';
        _currentUser = null;
        _xp = 0;
        _streak = 0;
        _completedWordIds = {};
        _activePracticeDates = {};
        _selectedUnitIndex = 0;
        _loaded = true;
        notifyListeners();
        return;
      }

      final restoredProfile = UserProfile(
        name: cloud.name,
        username: cloud.username,
        email: cloud.email,
        authProvider: cloud.authProvider,
        profileCompleted: true,
        createdAt: DateTime.now(),
      );
      await storage.saveAccount(restoredProfile);
      await storage.setCurrentUsername(cloud.username);
      _loadUserSession(restoredProfile);
      await _mergeCloudProfileIntoSession(cloud, restoredProfile);
      _loaded = true;
      notifyListeners();
      return;
    }

    // 2. Otherwise load local registered OR offline guest session
    final currentUsername = storage.getCurrentUsername();
    final accounts = storage.getAccounts();
    if (currentUsername != null && accounts.containsKey(currentUsername)) {
      _loadUserSession(accounts[currentUsername]!);
      await _mergeFromCloudIfAvailable();
    } else {
      _currentUser = null;
      _xp = 0;
      _streak = 0;
      _completedWordIds = {};
      _activePracticeDates = {};
      _selectedUnitIndex = 0;
    }

    _loaded = true;
    notifyListeners();
  }

  void _loadUserSession(UserProfile user) {
    _currentUser = user;
    final u = user.username;
    _xp = storage.getXp(u);
    _streak = storage.getStreak(u);
    _completedWordIds = storage.getCompletedWords(u);
    _seenTutorialWordIds = storage.getSeenTutorialWords(u);
    _activePracticeDates = storage.getActivePracticeDates(u);

    final units = SignSystemCatalog.unitsFor(
      _settings.signSystemId,
      appLocaleCode: _settings.appLocaleCode,
    );
    var highestUnlocked = 0;
    for (var i = 0; i < units.length; i++) {
      if (isUnitUnlocked(i)) {
        highestUnlocked = i;
      }
    }
    _selectedUnitIndex = highestUnlocked;
  }

  Future<void> _mergeFromCloudIfAvailable() async {
    final sync = firebaseSync;
    final user = _currentUser;
    if (sync == null || !sync.isEnabled || user == null || user.isGuest) {
      return;
    }
    final cloud = await sync.fetchCurrentUserProfile();
    if (cloud == null) {
      unawaited(_syncCurrentUserToCloud());
      return;
    }
    await _mergeCloudProfileIntoSession(cloud, user);
  }

  Future<void> _mergeCloudProfileIntoSession(
    CloudUserProfile cloud,
    UserProfile user,
  ) async {
    var changed = false;
    if (cloud.xp > _xp) {
      _xp = cloud.xp;
      await storage.setXp(user.username, _xp);
      changed = true;
    }
    if (cloud.streak > _streak) {
      _streak = cloud.streak;
      await storage.setStreak(user.username, _streak);
      changed = true;
    }
    if (cloud.completedWordIds.isNotEmpty) {
      final mergedWords = {..._completedWordIds, ...cloud.completedWordIds};
      if (mergedWords.length > _completedWordIds.length) {
        _completedWordIds = mergedWords;
        await storage.setCompletedWords(user.username, _completedWordIds);
        changed = true;
      }
    }
    if (cloud.activePracticeDates.isNotEmpty) {
      final mergedDates = {
        ..._activePracticeDates,
        ...cloud.activePracticeDates,
      };
      if (mergedDates.length > _activePracticeDates.length) {
        _activePracticeDates = mergedDates;
        await storage.setActivePracticeDates(
          user.username,
          _activePracticeDates,
        );
        changed = true;
      }
    }
    if (changed) {
      _loadUserSession(user);
    }
  }

  String _countryFromLocale(String appLocaleCode) {
    final parts = appLocaleCode.split('-');
    return parts.length >= 2 ? parts.last.trim().toUpperCase() : '';
  }

  Future<void> _syncCurrentUserToCloud() async {
    final sync = firebaseSync;
    final user = _currentUser;
    if (sync == null || !sync.isEnabled || user == null || user.isGuest) {
      return;
    }
    await sync.syncUserProgress(
      name: user.name,
      username: user.username,
      email: user.email,
      authProvider: user.authProvider,
      profileCompleted: user.profileCompleted,
      xp: _xp,
      streak: _streak,
      completedWordIds: _completedWordIds,
      activePracticeDates: _activePracticeDates,
      leagueName: leagueName,
      signSystemId: _settings.signSystemId,
      countryCode: _countryFromLocale(_settings.appLocaleCode),
    );
  }

  /// Starts or resumes full-offline anonymous guest mode.
  Future<void> continueAsGuest() async {
    final accounts = storage.getAccounts();
    final guest = accounts[guestUsername] ??
        UserProfile(
          name: 'Tamu',
          username: guestUsername,
          isGuest: true,
          authProvider: 'guest',
          profileCompleted: true,
          createdAt: DateTime.now(),
        );
    await storage.saveAccount(guest);
    await storage.setCurrentUsername(guestUsername);
    _needsProfileCompletion = false;
    _loadUserSession(guest);
    notifyListeners();
  }

  ({
    int xp,
    int streak,
    Set<String> words,
    Set<String> dates,
    String? lastDate,
  }) _captureGuestProgress() {
    if (!isGuest) {
      return (
        xp: 0,
        streak: 0,
        words: const <String>{},
        dates: const <String>{},
        lastDate: null,
      );
    }
    return (
      xp: _xp,
      streak: _streak,
      words: Set<String>.from(_completedWordIds),
      dates: Set<String>.from(_activePracticeDates),
      lastDate: storage.getLastPracticeDate(guestUsername),
    );
  }

  Future<void> _clearGuestStoredData() async {
    await storage.setXp(guestUsername, 0);
    await storage.setStreak(guestUsername, 0);
    await storage.setCompletedWords(guestUsername, const {});
    await storage.setActivePracticeDates(guestUsername, const {});
  }

  Future<String?> register({
    required String name,
    required String username,
    String email = '',
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanUser = username.trim().toLowerCase().replaceAll('@', '');
    final cleanEmail = email.trim().toLowerCase();

    if (cleanName.isEmpty) {
      return 'Nama wajib diisi.';
    }
    if (cleanUser.length < 3 || !RegExp(r'^[a-z0-9_.]+$').hasMatch(cleanUser)) {
      return 'Username minimal 3 karakter (huruf, angka, titik, atau _).';
    }
    if (cleanUser == guestUsername) {
      return 'Username tersebut tidak tersedia.';
    }
    if (cleanEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      return 'Format email tidak valid.';
    }
    if (password.length < 4) {
      return 'Kata sandi minimal 4 karakter.';
    }

    final accounts = storage.getAccounts();
    final emailInUseLocally = cleanEmail.isNotEmpty &&
        accounts.values.any(
          (a) => !a.isGuest && a.email.toLowerCase() == cleanEmail,
        );
    if (accounts.containsKey(cleanUser) || emailInUseLocally) {
      final loginId = cleanEmail.isNotEmpty ? cleanEmail : cleanUser;
      final autoLoginErr = await login(
        identifier: loginId,
        password: password,
      );
      if (autoLoginErr == null) {
        return null;
      }
      return 'Akun sudah terdaftar. Kata sandi salah untuk masuk.';
    }

    final guestData = _captureGuestProgress();

    if (firebaseSync?.isEnabled == true) {
      final cloudError = await firebaseSync!.registerUser(
        name: cleanName,
        username: cleanUser,
        email: cleanEmail,
        password: password,
        xp: guestData.xp,
        streak: guestData.streak,
        completedWordIds: guestData.words,
        activePracticeDates: guestData.dates,
        leagueName: guestData.xp >= 900
            ? 'Emas'
            : (guestData.xp >= 400 ? 'Perak' : 'Perunggu'),
      );
      if (cloudError == '__ALREADY_EXISTS__') {
        final loginId = cleanEmail.isNotEmpty ? cleanEmail : cleanUser;
        final autoLoginErr = await login(
          identifier: loginId,
          password: password,
        );
        if (autoLoginErr == null) {
          return null;
        }
        return 'Akun sudah terdaftar. Kata sandi salah untuk masuk.';
      }
      if (cloudError != null) {
        return cloudError;
      }
    }

    final profile = UserProfile(
      name: cleanName,
      username: cleanUser,
      email: cleanEmail,
      passwordHash: LocalStorageService.hashPassword(cleanUser, password),
      isGuest: false,
      authProvider: 'email',
      profileCompleted: true,
      createdAt: DateTime.now(),
    );

    await storage.saveAccount(profile);
    await storage.setCurrentUsername(cleanUser);
    await storage.setXp(cleanUser, guestData.xp);
    await storage.setStreak(cleanUser, guestData.streak);
    await storage.setCompletedWords(cleanUser, guestData.words);
    await storage.setActivePracticeDates(cleanUser, guestData.dates);
    if (guestData.lastDate != null) {
      await storage.setLastPracticeDate(cleanUser, guestData.lastDate!);
    }
    if (guestData.xp > 0 || guestData.words.isNotEmpty) {
      await _clearGuestStoredData();
    }

    _needsProfileCompletion = false;
    _loadUserSession(profile);
    notifyListeners();
    return null;
  }

  Future<String?> login({
    String? identifier,
    String? username,
    required String password,
  }) async {
    final rawId = (identifier ?? username ?? '').trim().toLowerCase();
    if (rawId.isEmpty || password.isEmpty) {
      return 'Email/username dan kata sandi wajib diisi.';
    }

    final accounts = storage.getAccounts();
    UserProfile? localProfile;
    if (rawId.contains('@')) {
      for (final acc in accounts.values) {
        if (!acc.isGuest && acc.email.toLowerCase() == rawId) {
          localProfile = acc;
          break;
        }
      }
    } else {
      final cleanUser = rawId.replaceAll('@', '');
      final acc = accounts[cleanUser];
      if (acc != null && !acc.isGuest) {
        localProfile = acc;
      }
    }

    if (localProfile == null) {
      if (firebaseSync?.isEnabled == true) {
        final cloudRes = await firebaseSync!.loginWithIdentifier(
          identifier: rawId,
          password: password,
        );
        if (cloudRes.errorMessage != null) {
          return cloudRes.errorMessage;
        }
        final cloudProfile = cloudRes.profile;
        if (cloudProfile == null || !cloudProfile.isComplete) {
          return 'Akun tidak ditemukan.';
        }
        final restored = UserProfile(
          name: cloudProfile.name,
          username: cloudProfile.username,
          email: cloudProfile.email,
          passwordHash: LocalStorageService.hashPassword(
            cloudProfile.username,
            password,
          ),
          authProvider: cloudProfile.authProvider,
          profileCompleted: true,
          createdAt: DateTime.now(),
        );
        await storage.saveAccount(restored);
        await storage.setCurrentUsername(restored.username);
        _loadUserSession(restored);
        await _mergeCloudProfileIntoSession(cloudProfile, restored);
        notifyListeners();
        return null;
      }
      return 'Akun tidak ditemukan.';
    }

    final expectedHash = LocalStorageService.hashPassword(
      localProfile.username,
      password,
    );
    if (localProfile.passwordHash.isNotEmpty &&
        localProfile.passwordHash != expectedHash) {
      return 'Kata sandi salah.';
    }

    if (firebaseSync?.isEnabled == true) {
      final cloudRes = await firebaseSync!.loginWithIdentifier(
        identifier: rawId,
        password: password,
        fallbackLocalEmail: localProfile.email,
      );
      if (cloudRes.errorMessage != null &&
          localProfile.passwordHash.isEmpty) {
        return cloudRes.errorMessage;
      }
    }

    await storage.setCurrentUsername(localProfile.username);
    _needsProfileCompletion = false;
    _loadUserSession(localProfile);
    await _mergeFromCloudIfAvailable();
    unawaited(_syncCurrentUserToCloud());
    notifyListeners();
    return null;
  }

  Future<GoogleSignInOutcome> signInWithGoogle() async {
    _lastAuthError = null;
    if (firebaseSync?.isEnabled != true) {
      _lastAuthError = 'Layanan Google Sign-In belum aktif offline.';
      return GoogleSignInOutcome.failed;
    }

    final res = await firebaseSync!.signInWithGoogle();
    if (res.cancelled) {
      return GoogleSignInOutcome.cancelled;
    }
    if (res.user == null) {
      _lastAuthError = res.errorMessage ?? 'Gagal masuk dengan Google.';
      return GoogleSignInOutcome.failed;
    }

    final fbUser = res.user!;
    final cloud = await firebaseSync!.fetchCurrentUserProfile();
    if (cloud == null || !cloud.isComplete) {
      _needsProfileCompletion = true;
      _pendingGoogleName =
          (cloud?.name.isNotEmpty == true ? cloud!.name : fbUser.displayName) ??
              '';
      _pendingGoogleEmail =
          (cloud?.email.isNotEmpty == true ? cloud!.email : fbUser.email) ?? '';
      notifyListeners();
      return GoogleSignInOutcome.needsProfile;
    }

    final guestData = _captureGuestProgress();
    final mergedProfile = UserProfile(
      name: cloud.name,
      username: cloud.username,
      email: cloud.email,
      isGuest: false,
      authProvider: 'google',
      profileCompleted: true,
      createdAt: DateTime.now(),
    );

    await storage.saveAccount(mergedProfile);
    await storage.setCurrentUsername(mergedProfile.username);
    if (guestData.xp > 0 || guestData.words.isNotEmpty) {
      final existingXp = storage.getXp(mergedProfile.username);
      await storage.setXp(
        mergedProfile.username,
        existingXp > guestData.xp ? existingXp : guestData.xp,
      );
      final mergedWords = {
        ...storage.getCompletedWords(mergedProfile.username),
        ...guestData.words,
      };
      await storage.setCompletedWords(mergedProfile.username, mergedWords);
      await _clearGuestStoredData();
    }

    _needsProfileCompletion = false;
    _loadUserSession(mergedProfile);
    await _mergeCloudProfileIntoSession(cloud, mergedProfile);
    unawaited(_syncCurrentUserToCloud());
    notifyListeners();
    return GoogleSignInOutcome.completed;
  }

  Future<String?> completeGoogleProfile({
    required String name,
    required String username,
  }) async {
    final cleanName = name.trim();
    final cleanUser = username.trim().toLowerCase().replaceAll('@', '');
    if (cleanName.isEmpty) {
      return 'Nama wajib diisi.';
    }
    if (cleanUser.length < 3 || !RegExp(r'^[a-z0-9_.]+$').hasMatch(cleanUser)) {
      return 'Username minimal 3 karakter (huruf, angka, titik, atau _).';
    }
    if (cleanUser == guestUsername) {
      return 'Username tersebut tidak tersedia.';
    }

    final guestData = _captureGuestProgress();
    final email = _pendingGoogleEmail.isNotEmpty
        ? _pendingGoogleEmail
        : (firebaseSync?.currentFirebaseUser?.email ?? '');

    if (firebaseSync?.isEnabled == true) {
      final err = await firebaseSync!.completeGoogleProfile(
        name: cleanName,
        username: cleanUser,
        xp: guestData.xp,
        streak: guestData.streak,
        completedWordIds: guestData.words,
        activePracticeDates: guestData.dates,
        leagueName: guestData.xp >= 900
            ? 'Emas'
            : (guestData.xp >= 400 ? 'Perak' : 'Perunggu'),
      );
      if (err != null) {
        return err;
      }
    }

    final profile = UserProfile(
      name: cleanName,
      username: cleanUser,
      email: email.toLowerCase(),
      isGuest: false,
      authProvider: 'google',
      profileCompleted: true,
      createdAt: DateTime.now(),
    );

    await storage.saveAccount(profile);
    await storage.setCurrentUsername(cleanUser);
    await storage.setXp(cleanUser, guestData.xp);
    await storage.setStreak(cleanUser, guestData.streak);
    await storage.setCompletedWords(cleanUser, guestData.words);
    await storage.setActivePracticeDates(cleanUser, guestData.dates);
    if (guestData.lastDate != null) {
      await storage.setLastPracticeDate(cleanUser, guestData.lastDate!);
    }
    if (guestData.xp > 0 || guestData.words.isNotEmpty) {
      await _clearGuestStoredData();
    }

    _needsProfileCompletion = false;
    _pendingGoogleName = '';
    _pendingGoogleEmail = '';
    _loadUserSession(profile);
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    await firebaseSync?.signOut();
    await storage.setCurrentUsername(null);
    _needsProfileCompletion = false;
    _pendingGoogleName = '';
    _pendingGoogleEmail = '';
    _currentUser = null;
    _xp = 0;
    _streak = 0;
    _completedWordIds = {};
    _seenTutorialWordIds = {};
    _activePracticeDates = {};
    _selectedUnitIndex = 0;
    notifyListeners();
  }

  List<LearningUnit> get activeUnits => SignSystemCatalog.unitsFor(
        _settings.signSystemId,
        appLocaleCode: _settings.appLocaleCode,
      );

  bool isUnitUnlocked(int unitIndex) {
    final units = activeUnits;
    if (unitIndex <= 0) return true;
    if (unitIndex >= units.length) return false;
    return _completedWordIds.contains(units[unitIndex - 1].bossScenario.id);
  }

  bool isUnitCompleted(int unitIndex) {
    final units = activeUnits;
    if (unitIndex < 0 || unitIndex >= units.length) return false;
    final unit = units[unitIndex];
    return unit.words.every((w) => _completedWordIds.contains(w.id)) &&
        _completedWordIds.contains(unit.bossScenario.id);
  }

  bool isWordCompleted(String wordId) => _completedWordIds.contains(wordId);

  bool hasSeenTutorial(String wordId) =>
      _seenTutorialWordIds.contains(wordId) ||
      _completedWordIds.contains(wordId);

  Future<void> markTutorialSeen(String wordId) async {
    if (_seenTutorialWordIds.contains(wordId)) return;
    _seenTutorialWordIds = {..._seenTutorialWordIds, wordId};
    final u = _currentUser?.username ?? '';
    if (u.isNotEmpty) {
      await storage.setSeenTutorialWords(u, _seenTutorialWordIds);
    }
    notifyListeners();
  }

  Future<void> recordAbPracticeResult({
    required String variant,
    required int durationMs,
  }) async {
    await storage.recordAbTrial(variant: variant, durationMs: durationMs);
    _abStats = storage.getAbStats();
    notifyListeners();
  }

  bool isWordUnlocked(String wordId) {
    final units = activeUnits;
    for (var uIdx = 0; uIdx < units.length; uIdx++) {
      final words = units[uIdx].words;
      for (var wIdx = 0; wIdx < words.length; wIdx++) {
        if (words[wIdx].id == wordId) {
          if (!isUnitUnlocked(uIdx)) return false;
          if (wIdx == 0) return true;
          return _completedWordIds.contains(words[wIdx - 1].id);
        }
      }
    }
    return false;
  }

  bool isBossUnlocked(LearningUnit unit) {
    final units = activeUnits;
    final uIdx = units.indexWhere((u) => u.id == unit.id);
    if (uIdx < 0 || !isUnitUnlocked(uIdx)) return false;
    return unit.words.every((w) => _completedWordIds.contains(w.id));
  }

  bool isBossCompleted(LearningUnit unit) =>
      _completedWordIds.contains(unit.bossScenario.id);

  int completedCountInUnit(LearningUnit unit) =>
      unit.words.where((w) => _completedWordIds.contains(w.id)).length;

  /// Builds a Duolingo-style practice queue:
  /// - 2 practice attempts for [targetWord] (allows instant retry & mastery)
  /// - Up to 8 spaced-review prompts sampled from mastered words in current
  ///   & previous units (including 'halo' once mastered), capped at 10 total.
  List<PracticePromptItem> buildPracticeSessionQueue(BisindoWord targetWord) {
    final catalogWords = SignSystemCatalog.wordsFor(_settings.signSystemId);
    final mastered = catalogWords
        .where((w) => w.id != targetWord.id && _completedWordIds.contains(w.id))
        .toList();
    final priorUnits =
        mastered.where((w) => w.unitId != targetWord.unitId).toList();
    final sameUnit = mastered
        .where((w) => w.unitId == targetWord.unitId)
        .toList()
        .reversed
        .toList();

    final reviewPool = <BisindoWord>[];
    var pIdx = 0;
    var sIdx = 0;
    while ((pIdx < priorUnits.length || sIdx < sameUnit.length) &&
        reviewPool.length < 8) {
      if (pIdx < priorUnits.length && reviewPool.length < 8) {
        reviewPool.add(priorUnits[pIdx++]);
      }
      if (sIdx < sameUnit.length && reviewPool.length < 8) {
        reviewPool.add(sameUnit[sIdx++]);
      }
    }

    return [
      PracticePromptItem(
        word: targetWord,
        isReview: false,
        attemptNumber: 1,
        totalAttempts: 2,
      ),
      PracticePromptItem(
        word: targetWord,
        isReview: false,
        attemptNumber: 2,
        totalAttempts: 2,
      ),
      for (final rev in reviewPool)
        PracticePromptItem(word: rev, isReview: true),
    ];
  }

  /// Returns the ordered list of distinct signs that appear in the module's
  /// practice session (starting with [targetWord] followed by any review words),
  /// so the tutorial screen demonstrates every sign tested in that module.
  List<BisindoWord> buildModuleTutorialWords(BisindoWord targetWord) {
    final seen = <String>{};
    final out = <BisindoWord>[];
    for (final item in buildPracticeSessionQueue(targetWord)) {
      if (seen.add(item.word.id)) {
        out.add(item.word);
      }
    }
    return out;
  }

  void selectUnit(int index) {
    if (index < 0 || index >= activeUnits.length) return;
    if (!isUnitUnlocked(index)) return;
    if (_selectedUnitIndex == index) return;
    _selectedUnitIndex = index;
    notifyListeners();
  }

  Future<void> completeLesson(String wordId, int earnedXp) async {
    _xp += earnedXp;
    _completedWordIds = {..._completedWordIds, wordId};

    final now = DateTime.now();
    final today = _isoDate(now);
    final yesterday = _isoDate(now.subtract(const Duration(days: 1)));

    final username = _currentUser?.username ?? '';
    if (!_activePracticeDates.contains(today)) {
      _activePracticeDates = {..._activePracticeDates, today};
      final last =
          username.isNotEmpty ? storage.getLastPracticeDate(username) : null;
      _streak = (last == yesterday) ? _streak + 1 : 1;
      if (username.isNotEmpty) {
        await storage.setLastPracticeDate(username, today);
        await storage.setStreak(username, _streak);
        await storage.setActivePracticeDates(username, _activePracticeDates);
      }
    }

    if (username.isNotEmpty) {
      await storage.setXp(username, _xp);
      await storage.setCompletedWords(username, _completedWordIds);
    }
    unawaited(_syncCurrentUserToCloud());
    notifyListeners();
  }

  static String _isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> updateSettings(AccessibilitySettings next) async {
    final systemChanged = _settings.signSystemId != next.signSystemId ||
        _settings.appLocaleCode != next.appLocaleCode;
    _settings = next;
    final unitCount = activeUnits.length;
    if (_selectedUnitIndex >= unitCount) {
      _selectedUnitIndex = unitCount > 0 ? unitCount - 1 : 0;
    }
    await storage.saveSettings(next);
    if (systemChanged) {
      unawaited(_syncCurrentUserToCloud());
    }
    notifyListeners();
  }

  Future<CustomDialectEntry> addCustomDialect(CustomDialectEntry entry) async {
    final saved = await storage.insertCustomDialect(entry);
    _customDialects = [saved, ..._customDialects];
    notifyListeners();
    return saved;
  }

  Future<void> deleteCustomDialect(int id) async {
    await storage.deleteCustomDialect(id);
    _customDialects = _customDialects.where((e) => e.id != id).toList();
    notifyListeners();
  }

  String exportDialectJson(CustomDialectEntry entry) {
    return storage.exportDialectSkeletonJson(entry);
  }
}
