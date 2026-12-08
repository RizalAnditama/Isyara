import 'package:flutter/foundation.dart';

import '../data/bisindo_curriculum.dart';
import '../models/accessibility_settings.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../models/user_profile.dart';
import '../services/local_storage_service.dart';

class AppState extends ChangeNotifier {
  final LocalStorageService storage;

  UserProfile? _currentUser;
  int _xp = 0;
  int _streak = 0;
  Set<String> _completedWordIds = {};
  Set<String> _activePracticeDates = {};
  int _selectedUnitIndex = 0;

  AccessibilitySettings _settings = const AccessibilitySettings();
  List<CustomDialectEntry> _customDialects = [];
  bool _loaded = false;

  AppState({required this.storage});

  bool get isAuthenticated => _currentUser != null;
  UserProfile? get currentUser => _currentUser;
  bool get hasAnyRegisteredAccount => storage.getAccounts().isNotEmpty;

  int get xp => _xp;
  int get streak => _streak;
  Set<String> get completedWordIds => Set.unmodifiable(_completedWordIds);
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

  Future<void> init() async {
    await storage.init();
    _settings = storage.getSettings();
    _customDialects = await storage.getCustomDialects();

    final currentUsername = storage.getCurrentUsername();
    final accounts = storage.getAccounts();
    if (currentUsername != null && accounts.containsKey(currentUsername)) {
      _loadUserSession(accounts[currentUsername]!);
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
    _activePracticeDates = storage.getActivePracticeDates(u);

    var highestUnlocked = 0;
    for (var i = 0; i < BisindoCurriculum.units.length; i++) {
      if (isUnitUnlocked(i)) {
        highestUnlocked = i;
      }
    }
    _selectedUnitIndex = highestUnlocked;
  }

  Future<String?> register({
    required String name,
    required String username,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanUser = username.trim().toLowerCase().replaceAll('@', '');
    if (cleanName.isEmpty) {
      return 'Nama wajib diisi.';
    }
    if (cleanUser.length < 3 || !RegExp(r'^[a-z0-9_.]+$').hasMatch(cleanUser)) {
      return 'Username minimal 3 karakter (huruf, angka, titik, atau _).';
    }
    if (password.length < 4) {
      return 'Kata sandi minimal 4 karakter.';
    }

    final accounts = storage.getAccounts();
    if (accounts.containsKey(cleanUser)) {
      return 'Username sudah terdaftar.';
    }

    final profile = UserProfile(
      name: cleanName,
      username: cleanUser,
      passwordHash: LocalStorageService.hashPassword(cleanUser, password),
      createdAt: DateTime.now(),
    );

    await storage.saveAccount(profile);
    await storage.setCurrentUsername(cleanUser);
    await storage.setXp(cleanUser, 0);
    await storage.setStreak(cleanUser, 0);
    await storage.setCompletedWords(cleanUser, const {});
    await storage.setActivePracticeDates(cleanUser, const {});

    _loadUserSession(profile);
    notifyListeners();
    return null;
  }

  Future<String?> login({
    required String username,
    required String password,
  }) async {
    final cleanUser = username.trim().toLowerCase().replaceAll('@', '');
    if (cleanUser.isEmpty || password.isEmpty) {
      return 'Username dan kata sandi wajib diisi.';
    }

    final accounts = storage.getAccounts();
    final profile = accounts[cleanUser];
    if (profile == null) {
      return 'Akun tidak ditemukan.';
    }
    final expectedHash = LocalStorageService.hashPassword(cleanUser, password);
    if (profile.passwordHash != expectedHash) {
      return 'Kata sandi salah.';
    }

    await storage.setCurrentUsername(cleanUser);
    _loadUserSession(profile);
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    await storage.setCurrentUsername(null);
    _currentUser = null;
    _xp = 0;
    _streak = 0;
    _completedWordIds = {};
    _activePracticeDates = {};
    _selectedUnitIndex = 0;
    notifyListeners();
  }

  bool isUnitUnlocked(int unitIndex) {
    final units = BisindoCurriculum.units;
    if (unitIndex <= 0) return true;
    if (unitIndex >= units.length) return false;
    return _completedWordIds.contains(units[unitIndex - 1].bossScenario.id);
  }

  bool isUnitCompleted(int unitIndex) {
    final units = BisindoCurriculum.units;
    if (unitIndex < 0 || unitIndex >= units.length) return false;
    final unit = units[unitIndex];
    return unit.words.every((w) => _completedWordIds.contains(w.id)) &&
        _completedWordIds.contains(unit.bossScenario.id);
  }

  bool isWordCompleted(String wordId) => _completedWordIds.contains(wordId);

  bool isWordUnlocked(String wordId) {
    final units = BisindoCurriculum.units;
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
    final units = BisindoCurriculum.units;
    final uIdx = units.indexWhere((u) => u.id == unit.id);
    if (uIdx < 0 || !isUnitUnlocked(uIdx)) return false;
    return unit.words.every((w) => _completedWordIds.contains(w.id));
  }

  bool isBossCompleted(LearningUnit unit) =>
      _completedWordIds.contains(unit.bossScenario.id);

  int completedCountInUnit(LearningUnit unit) =>
      unit.words.where((w) => _completedWordIds.contains(w.id)).length;

  void selectUnit(int index) {
    if (index < 0 || index >= BisindoCurriculum.units.length) return;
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
      final last = username.isNotEmpty
          ? storage.getLastPracticeDate(username)
          : null;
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
    notifyListeners();
  }

  static String _isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> updateSettings(AccessibilitySettings next) async {
    _settings = next;
    await storage.saveSettings(next);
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
