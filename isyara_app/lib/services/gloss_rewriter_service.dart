import '../models/recognition_models.dart';

/// Two-Way BISINDO Gloss <-> Natural Indonesian Rewriter (< 5 ms offline engine).
/// Implements Topic-Comment / Time-Subject-Object-Verb reordering and NMM
/// question/negation wrapping for Sign-to-Text, and affix/stopword pruning
/// for Text-to-Sign.
class GlossRewriterService {
  static const Map<String, String> _wordDisplay = {
    'HALO': 'Halo',
    'TERIMA_KASIH': 'terima kasih',
    'TERIMA KASIH': 'terima kasih',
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
    'DIMANA': 'di mana',
    'DI MANA': 'di mana',
    'KAPAN': 'kapan',
    'SIAPA': 'siapa',
    'CARI': 'mencari',
    'BERANGKAT': 'berangkat',
    'DATANG': 'datang',
    'STASIUN': 'stasiun',
    'KAMPUS': 'kampus',
    'RUMAH': 'rumah',
    'SAKIT': 'sakit',
    'KEMARIN': 'kemarin',
    'BESOK': 'besok',
    'HARI': 'hari ini',
    'MAKAN': 'makan',
    'AIR': 'air',
    'TULI': 'Tuli',
    'DENGAR': 'dengar',
    'TIDAK': 'tidak',
  };

  static const Set<String> _timeTokens = {
    'KEMARIN',
    'BESOK',
    'PAGI',
    'SIANG',
    'SORE',
    'MALAM',
    'HARI',
  };

  static const Set<String> _subjectTokens = {
    'SAYA',
    'KAMU',
    'TEMAN',
    'KELUARGA',
    'IBU',
    'AYAH',
  };

  static const Set<String> _questionTokens = {
    'APA',
    'DIMANA',
    'DI MANA',
    'KAPAN',
    'SIAPA',
    'MENGAPA',
    'BAGAIMANA',
  };

  static const Set<String> _stopwords = {
    'yang',
    'dan',
    'di',
    'ke',
    'dari',
    'untuk',
    'pada',
    'dengan',
    'ini',
    'itu',
    'adalah',
    'sudah',
    'sedang',
    'akan',
    'mau',
    'ingin',
    'bisa',
    'juga',
    'ya',
    'dong',
    'nih',
    'sih',
    'lah',
    'kah',
    'pun',
    'mohon',
    'silakan',
  };

  /// Converts a sequence of BISINDO gloss tokens + NMM into natural Indonesian.
  String rewriteGlossToIndonesian(
    List<String> rawGlosses, {
    NmmMarker nmm = NmmMarker.neutral,
  }) {
    if (rawGlosses.isEmpty) return '';

    final tokens = rawGlosses
        .map((e) => e.trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return '';

    // Exact phrase templates for high-frequency campus/public-service demos
    final joined = tokens.join(' ');
    if (joined == 'PERMISI DIMANA' ||
        joined == 'STASIUN DIMANA TOLONG' ||
        joined == 'DIMANA STASIUN') {
      return 'Permisi, di mana arah menuju stasiun?';
    }
    if (joined == 'SAYA NAMA' || joined == 'NAMA SAYA') {
      return 'Perkenalkan, nama saya adalah...';
    }
    if (joined == 'SAYA BELAJAR BISINDO' || joined == 'BELAJAR BISINDO') {
      return 'Saya sedang belajar bahasa isyarat BISINDO.';
    }
    if (joined == 'TOLONG SAYA' || joined == 'SAYA TOLONG') {
      return 'Tolong bantu saya sebentar.';
    }

    // Slot-Template Reordering: [Polite] + [Time] + [Subject] + [Negation] + [Predicate/Topic] + [Question]
    final polite = <String>[];
    final time = <String>[];
    final subject = <String>[];
    final question = <String>[];
    final body = <String>[];
    var hasNegationToken = false;

    for (final t in tokens) {
      if (t == 'HALO' || t == 'PERMISI' || t == 'MAAF' || t == 'TERIMA KASIH' || t == 'TERIMA_KASIH') {
        polite.add(_pretty(t));
      } else if (_timeTokens.contains(t)) {
        time.add(_pretty(t));
      } else if (_subjectTokens.contains(t)) {
        subject.add(_pretty(t));
      } else if (_questionTokens.contains(t)) {
        question.add(_pretty(t));
      } else if (t == 'TIDAK' || t == 'BUKAN') {
        hasNegationToken = true;
      } else {
        body.add(_pretty(t));
      }
    }

    final hasQuestion = nmm == NmmMarker.question || question.isNotEmpty;
    final hasNegation = nmm == NmmMarker.negation || hasNegationToken;

    final segments = <String>[];
    if (polite.isNotEmpty) {
      segments.add('${_capitalize(polite.join(' '))},');
    }

    final core = <String>[];
    core.addAll(time);
    core.addAll(subject);
    if (hasNegation) {
      core.add('tidak');
    }
    if (question.isNotEmpty && body.isNotEmpty) {
      core.addAll(question);
      core.addAll(body);
    } else {
      core.addAll(body);
      core.addAll(question);
    }

    if (core.isEmpty && polite.isNotEmpty) {
      final base = _capitalize(polite.join(', '));
      if (hasQuestion) return '$base?';
      return '$base.';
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

  /// Converts natural spoken/typed Indonesian into BISINDO Gloss sequence
  /// (strips affixes me-/di-/ber- and stopwords, places time/topic first & question at end).
  List<String> rewriteIndonesianToGloss(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .trim();
    if (cleaned.isEmpty) return const [];

    // Multi-word BISINDO lexical units first
    var normalized = cleaned
        .replaceAll('terima kasih', 'TERIMA_KASIH')
        .replaceAll('di mana', 'DIMANA')
        .replaceAll('tidak apa apa', 'TIDAK APA');

    final rawWords = normalized.split(RegExp(r'\s+'));
    final timeSlots = <String>[];
    final subjectSlots = <String>[];
    final questionSlots = <String>[];
    final mainSlots = <String>[];

    for (final w in rawWords) {
      if (w.isEmpty) continue;
      if (w == 'TERIMA_KASIH' || w == 'DIMANA') {
        if (w == 'DIMANA') {
          questionSlots.add('DI MANA');
        } else {
          mainSlots.add('TERIMA KASIH');
        }
        continue;
      }
      if (_stopwords.contains(w)) continue;

      final root = _stripIndonesianAffix(w).toUpperCase();
      if (_timeTokens.contains(root)) {
        timeSlots.add(root);
      } else if (_subjectTokens.contains(root)) {
        subjectSlots.add(root);
      } else if (_questionTokens.contains(root)) {
        questionSlots.add(root);
      } else if (root == 'DIMANA') {
        questionSlots.add('DI MANA');
      } else {
        mainSlots.add(root);
      }
    }

    return [
      ...timeSlots,
      ...subjectSlots,
      ...mainSlots,
      ...questionSlots,
    ];
  }

  String _pretty(String token) {
    return _wordDisplay[token] ?? token.toLowerCase().replaceAll('_', ' ');
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }

  String _stripIndonesianAffix(String word) {
    if (word == 'berangkat' || word == 'belajar' || word == 'terima' || word == 'tolong' || word == 'permisi') {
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
    if (w.startsWith('di') && w.length > 4 && w != 'dimana') return w.substring(2);
    return w;
  }
}
