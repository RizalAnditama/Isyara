import 'package:flutter/foundation.dart';

import '../models/accessibility_settings.dart';
import '../models/recognition_models.dart';
import '../services/local_storage_service.dart';

class AppState extends ChangeNotifier {
  final LocalStorageService storage;

  int _xp = 340;
  int _streak = 7;
  Set<String> _completedWordIds = {'halo', 'terima_kasih'};
  AccessibilitySettings _settings = const AccessibilitySettings();
  List<CustomDialectEntry> _customDialects = [];
  bool _loaded = false;

  AppState({required this.storage});

  int get xp => _xp;
  int get streak => _streak;
  Set<String> get completedWordIds => Set.unmodifiable(_completedWordIds);
  AccessibilitySettings get settings => _settings;
  List<CustomDialectEntry> get customDialects =>
      List.unmodifiable(_customDialects);
  bool get isLoaded => _loaded;

  int get level => (_xp ~/ 120) + 1;

  String get leagueName {
    if (_xp >= 900) return 'Emas';
    if (_xp >= 550) return 'Perak';
    return 'Perunggu';
  }

  Future<void> init() async {
    await storage.init();
    _xp = storage.getXp();
    _streak = storage.getStreak();
    _completedWordIds = storage.getCompletedWords();
    _settings = storage.getSettings();
    _customDialects = await storage.getCustomDialects();
    _loaded = true;
    notifyListeners();
  }

  Future<void> completeLesson(String wordId, int earnedXp) async {
    _xp += earnedXp;
    _completedWordIds = {..._completedWordIds, wordId};

    final today = DateTime.now().toIso8601String().substring(0, 10);
    final last = storage.getLastPracticeDate();
    if (last != today) {
      if (last != null) {
        _streak += 1;
      }
      await storage.setLastPracticeDate(today);
      await storage.setStreak(_streak);
    }

    await storage.setXp(_xp);
    await storage.setCompletedWords(_completedWordIds);
    notifyListeners();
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
