import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../models/accessibility_settings.dart';
import '../models/recognition_models.dart';
import '../models/user_profile.dart';

/// Privacy-by-design local storage:
/// Only stores local user profile metadata, XP, streak, completed lesson IDs,
/// accessibility preferences, and anonymized skeleton sequences.
/// Never stores raw video frames, images, or audio recordings.
class LocalStorageService {
  static const _kAccountsKey = 'isyara_accounts_v1';
  static const _kCurrentUserKey = 'isyara_current_user_v1';
  static const _kSettingsKey = 'isyara_accessibility_settings';
  static const _kAbStatsKey = 'isyara_ab_demo_stats_v1';

  SharedPreferences? _prefs;
  Database? _db;

  // In-memory fallbacks when running in headless widget tests without platform channels.
  final Map<String, UserProfile> _memoryAccounts = {};
  String? _memoryCurrentUser;
  final Map<String, int> _memoryXp = {};
  final Map<String, int> _memoryStreak = {};
  final Map<String, String> _memoryLastDate = {};
  final Map<String, Set<String>> _memoryPracticeDates = {};
  final Map<String, Set<String>> _memoryCompletedWords = {};
  final Map<String, Set<String>> _memorySeenTutorials = {};
  Map<String, dynamic> _memoryAbStats = {};
  AccessibilitySettings _memorySettings = const AccessibilitySettings();

  final List<CustomDialectEntry> _memoryDialects = [];
  int _memoryNextId = 1;

  Future<void> init() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null;
    }
    if (_db == null) {
      try {
        final dbDir = await getDatabasesPath();
        final dbPath = p.join(dbDir, 'isyara_local.db');
        _db = await openDatabase(
          dbPath,
          version: 2,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE custom_dialects (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                word TEXT NOT NULL,
                sign_system_id TEXT NOT NULL DEFAULT 'bisindo',
                concept_id TEXT,
                region_tag TEXT NOT NULL,
                community_tag TEXT NOT NULL DEFAULT '',
                source TEXT NOT NULL DEFAULT 'self_recorded',
                samples_json TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
          },
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 2) {
              await db.execute(
                "ALTER TABLE custom_dialects ADD COLUMN sign_system_id TEXT NOT NULL DEFAULT 'bisindo'",
              );
              await db.execute(
                'ALTER TABLE custom_dialects ADD COLUMN concept_id TEXT',
              );
              await db.execute(
                "ALTER TABLE custom_dialects ADD COLUMN community_tag TEXT NOT NULL DEFAULT ''",
              );
              await db.execute(
                "ALTER TABLE custom_dialects ADD COLUMN source TEXT NOT NULL DEFAULT 'self_recorded'",
              );
            }
          },
        );
      } catch (_) {
        _db = null;
      }
    }
  }

  /// Salted deterministic password digest so plaintext passwords are never saved.
  static String hashPassword(String username, String password) {
    final input = '${username.trim().toLowerCase()}::$password::isyara_local';
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (var round = 0; round < 32; round++) {
      for (final code in utf8.encode(input)) {
        h1 ^= (code + round) & 0xff;
        h1 = (h1 * 0x01000193) & 0xffffffff;
        h2 ^= (h1 >> 3) ^ (code << (round % 5));
        h2 = ((h2 << 7) | ((h2 >> 25) & 0x7f)) & 0xffffffff;
      }
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  String _userScope(String username) => username.trim().toLowerCase();

  Map<String, UserProfile> getAccounts() {
    final raw = _prefs?.getString(_kAccountsKey);
    if (raw == null || raw.isEmpty) {
      return Map<String, UserProfile>.from(_memoryAccounts);
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String, UserProfile>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map<String, dynamic>) {
          final profile = UserProfile.fromMap(
            entry.value as Map<String, dynamic>,
          );
          if (profile.username.isNotEmpty) {
            out[profile.username] = profile;
          }
        }
      }
      return out;
    } catch (_) {
      return Map<String, UserProfile>.from(_memoryAccounts);
    }
  }

  Future<void> saveAccount(UserProfile user) async {
    final key = _userScope(user.username);
    final accounts = getAccounts();
    accounts[key] = user;
    _memoryAccounts[key] = user;
    final encoded = jsonEncode(
      accounts.map((k, v) => MapEntry(k, v.toMap())),
    );
    await _prefs?.setString(_kAccountsKey, encoded);
  }

  String? getCurrentUsername() {
    final stored = _prefs?.getString(_kCurrentUserKey);
    if (stored != null && stored.isNotEmpty) return stored;
    return _memoryCurrentUser;
  }

  Future<void> setCurrentUsername(String? username) async {
    final normalized = username?.trim().toLowerCase();
    _memoryCurrentUser =
        (normalized == null || normalized.isEmpty) ? null : normalized;
    if (_memoryCurrentUser == null) {
      await _prefs?.remove(_kCurrentUserKey);
    } else {
      await _prefs?.setString(_kCurrentUserKey, _memoryCurrentUser!);
    }
  }

  int getXp(String username) {
    final u = _userScope(username);
    return _prefs?.getInt('isyara_xp_$u') ?? _memoryXp[u] ?? 0;
  }

  Future<void> setXp(String username, int xp) async {
    final u = _userScope(username);
    _memoryXp[u] = xp;
    await _prefs?.setInt('isyara_xp_$u', xp);
  }

  int getStreak(String username) {
    final u = _userScope(username);
    return _prefs?.getInt('isyara_streak_$u') ?? _memoryStreak[u] ?? 0;
  }

  Future<void> setStreak(String username, int streak) async {
    final u = _userScope(username);
    _memoryStreak[u] = streak;
    await _prefs?.setInt('isyara_streak_$u', streak);
  }

  String? getLastPracticeDate(String username) {
    final u = _userScope(username);
    return _prefs?.getString('isyara_last_date_$u') ?? _memoryLastDate[u];
  }

  Future<void> setLastPracticeDate(String username, String isoDate) async {
    final u = _userScope(username);
    _memoryLastDate[u] = isoDate;
    await _prefs?.setString('isyara_last_date_$u', isoDate);
  }

  Set<String> getActivePracticeDates(String username) {
    final u = _userScope(username);
    final list = _prefs?.getStringList('isyara_dates_$u');
    if (list != null) return list.toSet();
    return Set<String>.from(_memoryPracticeDates[u] ?? const {});
  }

  Future<void> setActivePracticeDates(
    String username,
    Set<String> dates,
  ) async {
    final u = _userScope(username);
    _memoryPracticeDates[u] = Set<String>.from(dates);
    await _prefs?.setStringList('isyara_dates_$u', dates.toList());
  }

  Set<String> getCompletedWords(String username) {
    final u = _userScope(username);
    final list = _prefs?.getStringList('isyara_words_$u');
    if (list != null) return list.toSet();
    return Set<String>.from(_memoryCompletedWords[u] ?? const {});
  }

  Future<void> setCompletedWords(String username, Set<String> words) async {
    final u = _userScope(username);
    _memoryCompletedWords[u] = Set<String>.from(words);
    await _prefs?.setStringList('isyara_words_$u', words.toList());
  }

  Set<String> getSeenTutorialWords(String username) {
    final u = _userScope(username);
    final list = _prefs?.getStringList('isyara_seen_tutorials_$u');
    if (list != null) return list.toSet();
    return Set<String>.from(_memorySeenTutorials[u] ?? const {});
  }

  Future<void> setSeenTutorialWords(String username, Set<String> words) async {
    final u = _userScope(username);
    _memorySeenTutorials[u] = Set<String>.from(words);
    await _prefs?.setStringList('isyara_seen_tutorials_$u', words.toList());
  }

  Map<String, ({int trials, int totalDurationMs})> getAbStats() {
    Map<String, dynamic> rawMap = _memoryAbStats;
    final raw = _prefs?.getString(_kAbStatsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        rawMap = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    final out = <String, ({int trials, int totalDurationMs})>{};
    for (final v in const ['avatar_3d', 'human_video']) {
      final entry = rawMap[v];
      if (entry is Map) {
        out[v] = (
          trials: (entry['trials'] as num?)?.toInt() ?? 0,
          totalDurationMs: (entry['totalDurationMs'] as num?)?.toInt() ?? 0,
        );
      } else {
        out[v] = (trials: 0, totalDurationMs: 0);
      }
    }
    return out;
  }

  Future<void> recordAbTrial({
    required String variant,
    required int durationMs,
  }) async {
    final current = getAbStats();
    final safeVariant = variant == 'human_video' ? 'human_video' : 'avatar_3d';
    final prev = current[safeVariant] ?? (trials: 0, totalDurationMs: 0);
    final updated = {
      for (final e in current.entries)
        e.key: {
          'trials': e.key == safeVariant ? prev.trials + 1 : e.value.trials,
          'totalDurationMs': e.key == safeVariant
              ? prev.totalDurationMs + durationMs.clamp(500, 120000)
              : e.value.totalDurationMs,
        },
    };
    _memoryAbStats = updated;
    await _prefs?.setString(_kAbStatsKey, jsonEncode(updated));
  }

  AccessibilitySettings getSettings() {
    final raw = _prefs?.getString(_kSettingsKey);
    if (raw == null || raw.isEmpty) {
      return _memorySettings;
    }
    try {
      return AccessibilitySettings.fromMap(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return _memorySettings;
    }
  }

  Future<void> saveSettings(AccessibilitySettings settings) async {
    _memorySettings = settings;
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
        signSystemId: entry.signSystemId,
        conceptId: entry.conceptId,
        regionTag: entry.regionTag,
        communityTag: entry.communityTag,
        source: entry.source,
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
      signSystemId: entry.signSystemId,
      conceptId: entry.conceptId,
      regionTag: entry.regionTag,
      communityTag: entry.communityTag,
      source: entry.source,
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

  String exportDialectBundleJson(
    List<CustomDialectEntry> entries, {
    required String signSystemId,
    String communityTag = '',
  }) {
    return SkeletonPackBundle(
      signSystemId: signSystemId,
      communityTag: communityTag,
      entries: entries,
    ).toJsonString();
  }
}
