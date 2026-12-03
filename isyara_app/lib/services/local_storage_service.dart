import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../models/accessibility_settings.dart';
import '../models/recognition_models.dart';

/// Privacy-by-design local storage:
/// Only stores XP, streak, completed lesson IDs, accessibility preferences,
/// and anonymized normalized skeleton sequences for Kamus Dialek Pribadi.
/// Never stores raw video frames, images, or audio recordings.
class LocalStorageService {
  static const _kXpKey = 'isyara_xp';
  static const _kStreakKey = 'isyara_streak';
  static const _kLastPracticeDateKey = 'isyara_last_practice_date';
  static const _kCompletedWordsKey = 'isyara_completed_words';
  static const _kSettingsKey = 'isyara_accessibility_settings';

  SharedPreferences? _prefs;
  Database? _db;
  final List<CustomDialectEntry> _memoryDialects = [];
  int _memoryNextId = 1;

  Future<void> init() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {}
    if (_db == null) {
      try {
        final dbDir = await getDatabasesPath();
        final dbPath = p.join(dbDir, 'isyara_local.db');
        _db = await openDatabase(
          dbPath,
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE custom_dialects (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                word TEXT NOT NULL,
                region_tag TEXT NOT NULL,
                samples_json TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
          },
        );
      } catch (_) {
        _db = null;
      }
    }
  }

  int getXp() => _prefs?.getInt(_kXpKey) ?? 340;

  Future<void> setXp(int xp) async {
    await _prefs?.setInt(_kXpKey, xp);
  }

  int getStreak() => _prefs?.getInt(_kStreakKey) ?? 7;

  Future<void> setStreak(int streak) async {
    await _prefs?.setInt(_kStreakKey, streak);
  }

  String? getLastPracticeDate() => _prefs?.getString(_kLastPracticeDateKey);

  Future<void> setLastPracticeDate(String isoDate) async {
    await _prefs?.setString(_kLastPracticeDateKey, isoDate);
  }

  Set<String> getCompletedWords() {
    final list = _prefs?.getStringList(_kCompletedWordsKey);
    if (list == null) {
      return {'halo', 'terima_kasih'};
    }
    return list.toSet();
  }

  Future<void> setCompletedWords(Set<String> words) async {
    await _prefs?.setStringList(_kCompletedWordsKey, words.toList());
  }

  AccessibilitySettings getSettings() {
    final raw = _prefs?.getString(_kSettingsKey);
    if (raw == null || raw.isEmpty) {
      return const AccessibilitySettings();
    }
    try {
      return AccessibilitySettings.fromMap(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const AccessibilitySettings();
    }
  }

  Future<void> saveSettings(AccessibilitySettings settings) async {
    await _prefs?.setString(_kSettingsKey, jsonEncode(settings.toMap()));
  }

  Future<List<CustomDialectEntry>> getCustomDialects() async {
    if (_db == null) return List.unmodifiable(_memoryDialects);
    final rows = await _db!.query(
      'custom_dialects',
      orderBy: 'created_at DESC',
    );
    return rows.map(CustomDialectEntry.fromDbMap).toList();
  }

  Future<CustomDialectEntry> insertCustomDialect(
    CustomDialectEntry entry,
  ) async {
    if (_db == null) {
      final saved = CustomDialectEntry(
        id: _memoryNextId++,
        word: entry.word,
        regionTag: entry.regionTag,
        samples: entry.samples,
        createdAt: entry.createdAt,
      );
      _memoryDialects.insert(0, saved);
      return saved;
    }
    final id = await _db!.insert('custom_dialects', entry.toDbMap());
    return CustomDialectEntry(
      id: id,
      word: entry.word,
      regionTag: entry.regionTag,
      samples: entry.samples,
      createdAt: entry.createdAt,
    );
  }

  Future<void> deleteCustomDialect(int id) async {
    if (_db == null) {
      _memoryDialects.removeWhere((e) => e.id == id);
      return;
    }
    await _db?.delete('custom_dialects', where: 'id = ?', whereArgs: [id]);
  }

  String exportDialectSkeletonJson(CustomDialectEntry entry) {
    return const JsonEncoder.withIndent('  ')
        .convert(entry.toAnonymousSkeletonJson());
  }
}
