import '../models/recognition_models.dart';

/// Multi-(AppLocale, SignSystem) Two-Way Linguistic Engine (< 5 ms offline).
/// Routes recognized sign glosses through canonical `conceptId`s so any
/// `Sign System` (BISINDO, ASL, BIM, ASEAN packs) pairs cleanly with any
/// `App Locale` (`id-ID`, `en-US`, `ms-MY`, plus foundational ASEAN fallbacks).
class GlossRewriterService {
  static const Map<String, String> _glossToConcept = {
    // BISINDO
    'HALO': 'halo',
    'TERIMA KASIH': 'terima_kasih',
    'TERIMA_KASIH': 'terima_kasih',
    'MAAF': 'maaf',
    'PERMISI': 'permisi',
    'TOLONG': 'tolong',
    'PAGI': 'pagi',
    'SAYA': 'saya',
    'TEMAN': 'teman',
    'KELUARGA': 'keluarga',
    'IBU': 'ibu',
    'AYAH': 'ayah',
    'NAMA': 'nama',
    'BELAJAR': 'belajar',
    'APA': 'apa',
    'DIMANA': 'dimana',
    'DI MANA': 'dimana',
    'KAPAN': 'kapan',
    'SIAPA': 'siapa',
    'CARI': 'cari',
    'BERANGKAT': 'berangkat',
    'DATANG': 'datang',
    // ASL
    'HELLO': 'halo',
    'THANK YOU': 'terima_kasih',
    'SORRY': 'maaf',
    'EXCUSE ME': 'permisi',
    'HELP': 'tolong',
    'MORNING': 'pagi',
    'I': 'saya',
    'ME': 'saya',
    'FRIEND': 'teman',
    'FAMILY': 'keluarga',
    'MOTHER': 'ibu',
    'FATHER': 'ayah',
    'NAME': 'nama',
    'LEARN': 'belajar',
    'WHAT': 'apa',
    'WHERE': 'dimana',
    'WHEN': 'kapan',
    'WHO': 'siapa',
    'SEARCH': 'cari',
    'GO': 'berangkat',
    'COME': 'datang',
    // BIM extra lexical variants
    'HAI': 'halo',
    'TUMPANG LALU': 'permisi',
    'KAWAN': 'teman',
    'BAPA': 'ayah',
    'BILA': 'kapan',
    'PERGI': 'berangkat',
  };

  static const Map<String, Map<String, String>> _conceptDisplayByLang = {
    'id': {
      'halo': 'Halo',
      'terima_kasih': 'terima kasih',
      'maaf': 'maaf',
      'permisi': 'permisi',
      'tolong': 'tolong',
      'pagi': 'pagi',
      'saya': 'saya',
      'teman': 'teman',
      'keluarga': 'keluarga',
      'ibu': 'ibu',
      'ayah': 'ayah',
      'nama': 'nama',
      'belajar': 'belajar',
      'apa': 'apa',
      'dimana': 'di mana',
      'kapan': 'kapan',
      'siapa': 'siapa',
      'cari': 'mencari',
      'berangkat': 'berangkat',
      'datang': 'datang',
      'stasiun': 'stasiun',
      'kampus': 'kampus',
      'rumah': 'rumah',
      'sakit': 'sakit',
      'kemarin': 'kemarin',
      'besok': 'besok',
      'hari': 'hari ini',
      'makan': 'makan',
      'air': 'air',
      'tuli': 'Tuli',
      'dengar': 'dengar',
      'tidak': 'tidak',
    },
    'en': {
      'halo': 'Hello',
      'terima_kasih': 'thank you',
      'maaf': 'sorry',
      'permisi': 'excuse me',
      'tolong': 'help',
      'pagi': 'morning',
      'saya': 'I',
      'teman': 'friend',
      'keluarga': 'family',
      'ibu': 'mother',
      'ayah': 'father',
      'nama': 'name',
      'belajar': 'learn',
      'apa': 'what',
      'dimana': 'where',
      'kapan': 'when',
      'siapa': 'who',
      'cari': 'search',
      'berangkat': 'go',
      'datang': 'come',
      'stasiun': 'station',
      'kampus': 'campus',
      'rumah': 'home',
      'sakit': 'sick',
      'kemarin': 'yesterday',
      'besok': 'tomorrow',
      'hari': 'today',
      'makan': 'eat',
      'air': 'water',
      'tuli': 'Deaf',
      'dengar': 'hearing',
      'tidak': 'not',
    },
    'ms': {
      'halo': 'Hai',
      'terima_kasih': 'terima kasih',
      'maaf': 'maaf',
      'permisi': 'tumpang lalu',
      'tolong': 'tolong',
      'pagi': 'pagi',
      'saya': 'saya',
      'teman': 'kawan',
      'keluarga': 'keluarga',
      'ibu': 'ibu',
      'ayah': 'bapa',
      'nama': 'nama',
      'belajar': 'belajar',
      'apa': 'apa',
      'dimana': 'di mana',
      'kapan': 'bila',
      'siapa': 'siapa',
      'cari': 'mencari',
      'berangkat': 'pergi',
      'datang': 'datang',
      'stasiun': 'stesen',
      'kampus': 'kampus',
      'rumah': 'rumah',
      'sakit': 'sakit',
      'kemarin': 'semalam',
      'besok': 'esok',
      'hari': 'hari ini',
      'makan': 'makan',
      'air': 'air',
      'tuli': 'Pekak',
      'dengar': 'pendengar',
      'tidak': 'tidak',
    },
  };

  static const Set<String> _politeConcepts = {
    'halo',
    'permisi',
    'maaf',
    'terima_kasih',
  };
  static const Set<String> _timeConcepts = {
    'kemarin',
    'besok',
    'pagi',
    'siang',
    'sore',
    'malam',
    'hari',
  };
  static const Set<String> _subjectConcepts = {
    'saya',
    'kamu',
    'teman',
    'keluarga',
    'ibu',
    'ayah',
  };
  static const Set<String> _questionConcepts = {
    'apa',
    'dimana',
    'kapan',
    'siapa',
    'mengapa',
    'bagaimana',
  };

  static const Map<String, Set<String>> _stopwordsByLang = {
    'id': {
      'yang', 'dan', 'di', 'ke', 'dari', 'untuk', 'pada', 'dengan', 'ini',
      'itu', 'adalah', 'sudah', 'sedang', 'akan', 'mau', 'ingin', 'bisa',
      'juga', 'ya', 'dong', 'nih', 'sih', 'lah', 'kah', 'pun', 'mohon',
      'silakan',
    },
    'ms': {
      'yang', 'dan', 'di', 'ke', 'dari', 'untuk', 'pada', 'dengan', 'ini',
      'itu', 'ialah', 'adalah', 'sudah', 'sedang', 'akan', 'mahu', 'ingin',
      'boleh', 'juga', 'ya', 'lah', 'kah', 'pun', 'sila', 'tolonglah',
    },
    'en': {
      'the', 'a', 'an', 'is', 'am', 'are', 'was', 'were', 'be', 'been',
      'to', 'of', 'in', 'on', 'at', 'for', 'with', 'and', 'please', 'can',
      'could', 'would', 'will', 'do', 'does', 'did', 'this', 'that',
    },
  };

  /// Multi-(AppLocale, SignSystem) Sign-to-Text rewriter.
  String rewriteSignToText(
    List<String> rawGlosses, {
    String signSystemId = 'bisindo',
    String appLocaleCode = 'id-ID',
    NmmMarker nmm = NmmMarker.neutral,
  }) {
    if (rawGlosses.isEmpty) return '';
    final lang = _normalizeLang(appLocaleCode);
    final concepts = rawGlosses
        .map((e) => e.trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .map((t) => _glossToConcept[t] ?? t.toLowerCase())
        .toList();
    if (concepts.isEmpty) return '';

    final joined = concepts.join(' ');
    if (lang == 'id') {
      if (joined == 'permisi dimana' ||
          joined == 'stasiun dimana tolong' ||
          joined == 'dimana stasiun') {
        return 'Permisi, di mana arah menuju stasiun?';
      }
      if (joined == 'saya nama' || joined == 'nama saya') {
        return 'Perkenalkan, nama saya adalah...';
      }
      if (joined == 'saya belajar bisindo' || joined == 'belajar bisindo') {
        return 'Saya sedang belajar bahasa isyarat BISINDO.';
      }
      if (joined == 'tolong saya' || joined == 'saya tolong') {
        return 'Tolong bantu saya sebentar.';
      }
    } else if (lang == 'en') {
      if (joined == 'permisi dimana' ||
          joined == 'stasiun dimana tolong' ||
          joined == 'dimana stasiun') {
        return 'Excuse me, where is the way to the station?';
      }
      if (joined == 'saya nama' || joined == 'nama saya') {
        return 'Hello, my name is...';
      }
      if (joined == 'tolong saya' || joined == 'saya tolong') {
        return 'Please help me for a moment.';
      }
    } else if (lang == 'ms') {
      if (joined == 'permisi dimana' ||
          joined == 'stasiun dimana tolong' ||
          joined == 'dimana stasiun') {
        return 'Tumpang lalu, di manakah arah ke stesen?';
      }
      if (joined == 'saya nama' || joined == 'nama saya') {
        return 'Perkenalkan, nama saya ialah...';
      }
      if (joined == 'tolong saya' || joined == 'saya tolong') {
        return 'Tolong bantu saya sebentar.';
      }
    }

    final polite = <String>[];
    final time = <String>[];
    final subject = <String>[];
    final question = <String>[];
    final body = <String>[];
    var hasNegationToken = false;

    for (final c in concepts) {
      if (_politeConcepts.contains(c)) {
        polite.add(_pretty(c, lang));
      } else if (_timeConcepts.contains(c)) {
        time.add(_pretty(c, lang));
      } else if (_subjectConcepts.contains(c)) {
        subject.add(_pretty(c, lang));
      } else if (_questionConcepts.contains(c)) {
        question.add(_pretty(c, lang));
      } else if (c == 'tidak' || c == 'bukan' || c == 'not' || c == 'no') {
        hasNegationToken = true;
      } else {
        body.add(_pretty(c, lang));
      }
    }

    final hasQuestion = nmm == NmmMarker.question || question.isNotEmpty;
    final hasNegation = nmm == NmmMarker.negation || hasNegationToken;

    final segments = <String>[];
    if (polite.isNotEmpty) {
      segments.add('${_capitalize(polite.join(' '))},');
    }

    final core = <String>[];
    if (lang == 'en') {
      if (question.isNotEmpty) core.addAll(question);
      core.addAll(subject);
      if (hasNegation) core.add('not');
      core.addAll(body);
      core.addAll(time);
    } else {
      core.addAll(time);
      core.addAll(subject);
      if (hasNegation) core.add(_pretty('tidak', lang));
      if (question.isNotEmpty && body.isNotEmpty) {
        core.addAll(question);
        core.addAll(body);
      } else {
        core.addAll(body);
        core.addAll(question);
      }
    }

    if (core.isEmpty && polite.isNotEmpty) {
      final base = _capitalize(polite.join(', '));
      return hasQuestion ? '$base?' : '$base.';
    }

    final coreText = core.join(' ').trim();
    if (segments.isEmpty) {
      segments.add(_capitalize(coreText));
    } else {
      segments.add(coreText);
    }

    var sentence = segments.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (hasQuestion) {
      if (!sentence.endsWith('?')) sentence = '$sentence?';
    } else if (!sentence.endsWith('.')) {
      sentence = '$sentence.';
    }
    return sentence;
  }

  /// Multi-(AppLocale, SignSystem) Text-to-Sign conceptId sequence rewriter.
  List<String> rewriteTextToConceptIds(
    String input, {
    String appLocaleCode = 'id-ID',
    String signSystemId = 'bisindo',
  }) {
    final lang = _normalizeLang(appLocaleCode);
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .trim();
    if (cleaned.isEmpty) return const [];

    var normalized = cleaned
        .replaceAll('terima kasih', 'terima_kasih')
        .replaceAll('thank you', 'terima_kasih')
        .replaceAll('excuse me', 'permisi')
        .replaceAll('tumpang lalu', 'permisi')
        .replaceAll('di mana', 'dimana');

    final stopwords = _stopwordsByLang[lang] ?? _stopwordsByLang['en']!;
    final rawWords = normalized.split(RegExp(r'\s+'));
    final timeSlots = <String>[];
    final subjectSlots = <String>[];
    final questionSlots = <String>[];
    final mainSlots = <String>[];

    for (final w in rawWords) {
      if (w.isEmpty) continue;
      if (w == 'terima_kasih' || w == 'permisi') {
        mainSlots.add(w);
        continue;
      }
      if (w == 'dimana') {
        questionSlots.add('dimana');
        continue;
      }
      if (stopwords.contains(w)) continue;

      final root = (lang == 'id' || lang == 'ms')
          ? _stripMalayAffix(w)
          : _normalizeEnglishWord(w);
      final concept = _glossToConcept[root.toUpperCase()] ?? root;

      if (_timeConcepts.contains(concept)) {
        timeSlots.add(concept);
      } else if (_subjectConcepts.contains(concept)) {
        subjectSlots.add(concept);
      } else if (_questionConcepts.contains(concept)) {
        questionSlots.add(concept);
      } else {
        mainSlots.add(concept);
      }
    }

    return [
      ...timeSlots,
      ...subjectSlots,
      ...mainSlots,
      ...questionSlots,
    ];
  }

  /// Backward-compatible Indonesian wrapper.
  String rewriteGlossToIndonesian(
    List<String> rawGlosses, {
    NmmMarker nmm = NmmMarker.neutral,
  }) {
    return rewriteSignToText(
      rawGlosses,
      signSystemId: 'bisindo',
      appLocaleCode: 'id-ID',
      nmm: nmm,
    );
  }

  /// Backward-compatible Indonesian Text-to-Gloss wrapper.
  List<String> rewriteIndonesianToGloss(String input) {
    final concepts = rewriteTextToConceptIds(
      input,
      appLocaleCode: 'id-ID',
      signSystemId: 'bisindo',
    );
    return concepts
        .map((c) => c == 'terima_kasih'
            ? 'TERIMA KASIH'
            : (c == 'dimana' ? 'DI MANA' : c.toUpperCase()))
        .toList(growable: false);
  }

  String _normalizeLang(String locale) {
    final short = locale.split('-').first.toLowerCase();
    if (_conceptDisplayByLang.containsKey(short)) return short;
    if (short == 'fil' || short == 'tl') return 'en';
    return 'en';
  }

  String _pretty(String concept, String lang) {
    final map = _conceptDisplayByLang[lang] ?? _conceptDisplayByLang['en']!;
    return map[concept] ?? concept.replaceAll('_', ' ');
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }

  String _normalizeEnglishWord(String w) {
    switch (w) {
      case 'hello':
      case 'hi':
        return 'halo';
      case 'thanks':
        return 'terima_kasih';
      case 'sorry':
        return 'maaf';
      case 'help':
      case 'helping':
        return 'tolong';
      case 'morning':
        return 'pagi';
      case 'i':
      case 'me':
      case 'my':
        return 'saya';
      case 'friend':
      case 'friends':
        return 'teman';
      case 'family':
        return 'keluarga';
      case 'mother':
      case 'mom':
        return 'ibu';
      case 'father':
      case 'dad':
        return 'ayah';
      case 'name':
        return 'nama';
      case 'learn':
      case 'learning':
      case 'study':
        return 'belajar';
      case 'what':
        return 'apa';
      case 'where':
        return 'dimana';
      case 'when':
        return 'kapan';
      case 'who':
        return 'siapa';
      case 'search':
      case 'find':
      case 'looking':
        return 'cari';
      case 'go':
      case 'going':
      case 'leave':
        return 'berangkat';
      case 'come':
      case 'coming':
        return 'datang';
      default:
        return w;
    }
  }

  String _stripMalayAffix(String word) {
    if (word == 'berangkat' ||
        word == 'belajar' ||
        word == 'terima' ||
        word == 'tolong' ||
        word == 'permisi') {
      return word;
    }
    var w = word;
    if (w.endsWith('nya') && w.length > 5) {
      w = w.substring(0, w.length - 3);
    } else if (w.endsWith('kan') && w.length > 5) {
      w = w.substring(0, w.length - 3);
    }
    if (w.startsWith('mencari')) return 'cari';
    if (w.startsWith('membantu')) return 'tolong';
    if (w.startsWith('mem') && w.length > 5) return w.substring(3);
    if (w.startsWith('men') && w.length > 5) return w.substring(3);
    if (w.startsWith('me') && w.length > 4) return w.substring(2);
    if (w.startsWith('di') && w.length > 4 && w != 'dimana') {
      return w.substring(2);
    }
    if (w == 'pergi') return 'berangkat';
    if (w == 'kawan') return 'teman';
    if (w == 'bapa') return 'ayah';
    if (w == 'bila') return 'kapan';
    return w;
  }
}
