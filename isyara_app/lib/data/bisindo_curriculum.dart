import 'dart:convert';
import 'dart:ui';

import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';

class SignSystemCatalog {
  static final Map<String, List<SignWord>> _dynamicPacks = {};

  static void registerPackWords(String signSystemId, List<SignWord> words) {
    if (words.isEmpty) return;
    _dynamicPacks[signSystemId.trim().toLowerCase()] = List.unmodifiable(words);
  }

  static void unregisterPackWords(String signSystemId) {
    _dynamicPacks.remove(signSystemId.trim().toLowerCase());
  }

  static String toPackCurriculumJson(
    String signSystemId,
    List<SignWord> words,
  ) {
    final sys = signSystemId.trim().toLowerCase();
    return jsonEncode({
      'signSystemId': sys,
      'items': words
          .map(
            (w) => {
              'conceptId': w.conceptId,
              'signSystemId': sys,
              'gloss': w.gloss,
              'labels': w.localizedLabels,
              'unitId': w.unitId,
              'category': w.category.name,
              'handsRequired': w.handsRequired,
              'expectedNmm': w.expectedNmm.name,
              'allowHoldGesture': w.allowHoldGesture,
              'isForwardPush': w.isForwardPush,
              'iconKey': w.iconKey,
              'xpReward': w.xpReward,
              'localVideoAsset': 'assets/videos/$sys/${w.conceptId}.mp4',
            },
          )
          .toList(growable: false),
    });
  }

  /// Parses a pack `curriculum.json` file into `SignWord` entries, inheriting
  /// trajectory guides & defaults from the base curriculum when omitted.
  static List<SignWord> parsePackCurriculumJson(
    String rawJson, {
    required String signSystemId,
  }) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const [];
    final rawItems = decoded['items'] as List<dynamic>?;
    if (rawItems == null || rawItems.isEmpty) return const [];

    final sys = signSystemId.trim().toLowerCase();
    final out = <SignWord>[];
    for (final raw in rawItems) {
      if (raw is! Map<String, dynamic>) continue;
      final cid = (raw['conceptId'] as String? ?? '').trim();
      if (cid.isEmpty) continue;
      final base = BisindoCurriculum.findById(cid);
      final labelsRaw =
          (raw['labels'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
      final labels = labelsRaw.map(
        (k, v) => MapEntry(k.toString().toLowerCase(), v.toString()),
      );
      final catName = (raw['category'] as String? ?? '').trim();
      final cat = WordCategory.values.firstWhere(
        (c) => c.name == catName,
        orElse: () => base.category,
      );
      final nmmName = (raw['expectedNmm'] as String? ?? '').trim();
      final nmm = NmmMarker.values.firstWhere(
        (m) => m.name == nmmName,
        orElse: () => base.expectedNmm,
      );

      out.add(
        SignWord(
          conceptId: cid,
          signSystemId: sys,
          label: labels['en'] ?? labels.values.firstOrNull ?? base.label,
          gloss: (raw['gloss'] as String? ?? base.gloss).trim(),
          unitId: (raw['unitId'] as String? ?? base.unitId).trim(),
          category: cat,
          handsRequired:
              (raw['handsRequired'] as num?)?.toInt() ?? base.handsRequired,
          description: (raw['description'] as String? ?? base.description).trim(),
          coachingTip: (raw['coachingTip'] as String? ?? base.coachingTip).trim(),
          iconKey: (raw['iconKey'] as String? ?? base.iconKey).trim(),
          xpReward: (raw['xpReward'] as num?)?.toInt() ?? base.xpReward,
          trajectoryPoints: base.trajectoryPoints,
          secondaryTrajectoryPoints: base.secondaryTrajectoryPoints,
          expectedNmm: nmm,
          steps: base.steps,
          curvedTrajectory: base.curvedTrajectory,
          allowHoldGesture:
              raw['allowHoldGesture'] as bool? ?? base.allowHoldGesture,
          isForwardPush: raw['isForwardPush'] as bool? ?? base.isForwardPush,
          localVideoAsset:
              (raw['localVideoAsset'] as String?) ??
                  'assets/videos/$sys/$cid.mp4',
          localizedLabels: labels.isEmpty ? base.localizedLabels : labels,
        ),
      );
    }
    return out;
  }

  static List<SignWord> wordsFor(String signSystemId) {
    final sys = signSystemId.trim().toLowerCase();
    final dynamic = _dynamicPacks[sys];
    if (dynamic != null && dynamic.isNotEmpty) return dynamic;
    if (sys == 'bisindo') return BisindoCurriculum.allWords;
    if (sys == 'asl' || sys == 'bim') {
      return BisindoCurriculum.allWords
          .map((base) => _applyBuiltInOverride(sys, base))
          .toList(growable: false);
    }
    return BisindoCurriculum.allWords
        .map(
          (base) => SignWord(
            conceptId: base.conceptId,
            signSystemId: sys,
            label: base.label,
            gloss: base.gloss,
            unitId: base.unitId,
            category: base.category,
            handsRequired: base.handsRequired,
            description: base.description,
            coachingTip: base.coachingTip,
            iconKey: base.iconKey,
            xpReward: base.xpReward,
            trajectoryPoints: base.trajectoryPoints,
            secondaryTrajectoryPoints: base.secondaryTrajectoryPoints,
            expectedNmm: base.expectedNmm,
            steps: base.steps,
            curvedTrajectory: base.curvedTrajectory,
            allowHoldGesture: base.allowHoldGesture,
            isForwardPush: base.isForwardPush,
            localVideoAsset: 'assets/videos/$sys/${base.conceptId}.mp4',
            localizedLabels: base.localizedLabels,
          ),
        )
        .toList(growable: false);
  }

  static SignWord findById(
    String conceptId, {
    String signSystemId = 'bisindo',
  }) {
    final list = wordsFor(signSystemId);
    return list.firstWhere(
      (w) => w.conceptId == conceptId,
      orElse: () => list.first,
    );
  }

  static SignWord? findByLabelOrGloss(
    String query, {
    String signSystemId = 'bisindo',
  }) {
    final norm = query.trim().toLowerCase();
    for (final word in wordsFor(signSystemId)) {
      if (word.conceptId.toLowerCase() == norm ||
          word.label.toLowerCase() == norm ||
          word.gloss.toLowerCase() == norm ||
          word.localizedLabels.values.any((v) => v.toLowerCase() == norm)) {
        return word;
      }
    }
    return null;
  }

  static List<LearningUnit> unitsFor(
    String signSystemId, {
    String appLocaleCode = 'id-ID',
  }) {
    final lang = appLocaleCode.split('-').first.toLowerCase();
    final words = wordsFor(signSystemId);
    final sysLabel = signSystemId.toUpperCase();
    final titles = switch (lang) {
      'en' => const [
          ('Basic Greetings', 'Polite greetings for campus & transit'),
          ('Family & Identity', 'Self-introduction in class & community'),
          ('Public Services', 'Asking directions, time & urgent help'),
        ],
      'ms' => const [
          ('Sapaan Asas', 'Ucapan sopan di kampus & pengangkutan'),
          ('Keluarga & Identiti', 'Perkenalan diri di kelas & komuniti'),
          ('Perkhidmatan Awam', 'Menanya arah, masa & bantuan kecemasan'),
        ],
      _ => const [
          ('Sapaan Dasar', 'Salam sopan di kampus & transportasi'),
          ('Keluarga & Identitas', 'Perkenalan diri di kelas & komunitas'),
          ('Layanan Publik', 'Bertanya arah, waktu, & bantuan darurat'),
        ],
    };

    final baseUnits = BisindoCurriculum.units;
    return [
      for (var i = 0; i < baseUnits.length; i++)
        LearningUnit(
          id: baseUnits[i].id,
          number: baseUnits[i].number,
          title: titles[i].$1,
          subtitle: '$sysLabel: ${titles[i].$2}',
          words: words.where((w) => w.unitId == baseUnits[i].id).toList(),
          bossScenario: baseUnits[i].bossScenario,
        ),
    ];
  }

  static SignWord _applyBuiltInOverride(String sys, SignWord base) {
    final glossMap = sys == 'asl' ? _aslGlosses : _bimGlosses;
    final labelMap = base.localizedLabels;
    final resolvedLabel =
        sys == 'asl' ? (labelMap['en'] ?? base.label) : (labelMap['ms'] ?? base.label);

    var hands = base.handsRequired;
    var traj = base.trajectoryPoints;
    var secTraj = base.secondaryTrajectoryPoints;
    var isForward = base.isForwardPush;
    var desc = base.description;
    var tip = base.coachingTip;

    if (sys == 'asl') {
      switch (base.conceptId) {
        case 'halo':
          desc = 'Salute outward from the forehead with a flat palm.';
          tip = 'Start near the forehead and extend outward smoothly.';
        case 'permisi':
          hands = 2;
          secTraj = const [Offset(0.40, 0.60), Offset(0.48, 0.60)];
          desc = 'Brush dominant fingertips twice across your open support palm.';
          tip = 'Keep both hands clearly visible in front of the chest.';
        case 'keluarga':
          desc = 'Form F-handshapes (thumb-index pinch) with both hands and circle outward.';
          tip = 'Pinch thumb and index on both hands while extending the other three fingers.';
        case 'berangkat':
          hands = 2;
          isForward = true;
          secTraj = const [Offset(0.36, 0.56), Offset(0.28, 0.44)];
          desc = 'Arc both index fingers forward together from chest height.';
          tip = 'Point both index fingers and sweep forward cleanly.';
        case 'datang':
          hands = 2;
          secTraj = const [Offset(0.28, 0.44), Offset(0.38, 0.56)];
          desc = 'Beckon both index fingers inward toward your body.';
          tip = 'Keep both index fingers aligned while pulling inward.';
      }
    } else if (sys == 'bim') {
      switch (base.conceptId) {
        case 'maaf':
          hands = 2;
          secTraj = const [Offset(0.44, 0.56), Offset(0.46, 0.52)];
          desc = 'Press both flat palms gently together in front of the chest.';
          tip = 'Keep both palms together near chest level with a gentle nod.';
        case 'permisi':
          hands = 2;
          secTraj = const [Offset(0.42, 0.60), Offset(0.46, 0.52)];
          desc = 'Hold both flat palms politely and move forward slightly.';
          tip = 'Keep both palms parallel and lean slightly forward.';
        case 'keluarga':
          desc = 'Form F-handshapes with both hands and sweep outward into a circle.';
          tip = 'Use thumb-index pinch (F) with both hands.';
      }
    }

    return SignWord(
      conceptId: base.conceptId,
      signSystemId: sys,
      label: resolvedLabel,
      gloss: glossMap[base.conceptId] ?? base.gloss,
      unitId: base.unitId,
      category: base.category,
      handsRequired: hands,
      description: desc,
      coachingTip: tip,
      iconKey: base.iconKey,
      xpReward: base.xpReward,
      trajectoryPoints: traj,
      secondaryTrajectoryPoints: secTraj,
      expectedNmm: base.expectedNmm,
      steps: base.steps,
      curvedTrajectory: base.curvedTrajectory,
      allowHoldGesture: base.allowHoldGesture,
      isForwardPush: isForward,
      localVideoAsset: 'assets/videos/$sys/${base.conceptId}.mp4',
      localizedLabels: labelMap,
    );
  }

  static const Map<String, String> _aslGlosses = {
    'halo': 'HELLO',
    'terima_kasih': 'THANK YOU',
    'maaf': 'SORRY',
    'permisi': 'EXCUSE ME',
    'tolong': 'HELP',
    'pagi': 'MORNING',
    'saya': 'I',
    'teman': 'FRIEND',
    'keluarga': 'FAMILY',
    'ibu': 'MOTHER',
    'ayah': 'FATHER',
    'nama': 'NAME',
    'belajar': 'LEARN',
    'apa': 'WHAT',
    'dimana': 'WHERE',
    'kapan': 'WHEN',
    'siapa': 'WHO',
    'cari': 'SEARCH',
    'berangkat': 'GO',
    'datang': 'COME',
  };

  static const Map<String, String> _bimGlosses = {
    'halo': 'HAI',
    'terima_kasih': 'TERIMA KASIH',
    'maaf': 'MAAF',
    'permisi': 'TUMPANG LALU',
    'tolong': 'TOLONG',
    'pagi': 'PAGI',
    'saya': 'SAYA',
    'teman': 'KAWAN',
    'keluarga': 'KELUARGA',
    'ibu': 'IBU',
    'ayah': 'BAPA',
    'nama': 'NAMA',
    'belajar': 'BELAJAR',
    'apa': 'APA',
    'dimana': 'DI MANA',
    'kapan': 'BILA',
    'siapa': 'SIAPA',
    'cari': 'CARI',
    'berangkat': 'PERGI',
    'datang': 'DATANG',
  };
}

class BisindoCurriculum {
  static const List<SignWord> allWords = [
    // Unit 1: Sapaan Dasar (6 kata)
    SignWord(
      conceptId: 'halo',
      label: 'Halo',
      gloss: 'HALO',
      unitId: 'unit_1',
      category: WordCategory.sapaan,
      handsRequired: 1,
      description: 'Buka telapak tangan di samping kepala lalu ayunkan ke samping kanan dan kiri.',
      coachingTip: 'Buka kelima jari dengan jelas setinggi bahu atau kepala.',
      iconKey: 'waving_hand',
      trajectoryPoints: [Offset(0.58, 0.44), Offset(0.68, 0.36), Offset(0.78, 0.44)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/halo.mp4',
      localizedLabels: {'id': 'Halo', 'en': 'Hello', 'ms': 'Hai'},
      steps: [
        'Buka kelima jari tangan kanan selebar bahu/samping kepala.',
        'Ayunkan telapak tangan melengkung ke kanan dan kiri dua kali.',
      ],
    ),
    SignWord(
      conceptId: 'terima_kasih',
      label: 'Terima Kasih',
      gloss: 'TERIMA KASIH',
      unitId: 'unit_1',
      category: WordCategory.sapaan,
      handsRequired: 1,
      description: 'Tempelkan ujung jari di dagu lalu gerakkan tangan ke depan menuju lawan bicara.',
      coachingTip: 'Mulai dari dekat dagu, lalu dorong halus ke depan.',
      iconKey: 'volunteer_activism',
      trajectoryPoints: [Offset(0.50, 0.32), Offset(0.50, 0.45), Offset(0.55, 0.62)],
      curvedTrajectory: false,
      isForwardPush: true,
      localVideoAsset: 'assets/videos/bisindo/terima_kasih.mp4',
      localizedLabels: {'id': 'Terima Kasih', 'en': 'Thank You', 'ms': 'Terima Kasih'},
      steps: [
        'Rapatkan telapak tangan kanan menghadap wajah, ujung jari menyentuh dagu.',
        'Dorong telapak lurus ke depan menjauhi dagu sambil tersenyum.',
      ],
    ),
    SignWord(
      conceptId: 'maaf',
      label: 'Maaf',
      gloss: 'MAAF',
      unitId: 'unit_1',
      category: WordCategory.sapaan,
      handsRequired: 1,
      description: 'Kepalkan tangan ringan di depan dada lalu putar melingkar.',
      coachingTip: 'Posisikan tangan tepat di depan dada dan buat gerakan melingkar.',
      iconKey: 'front_hand',
      trajectoryPoints: [Offset(0.45, 0.58), Offset(0.58, 0.50), Offset(0.45, 0.46), Offset(0.45, 0.58)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/maaf.mp4',
      localizedLabels: {'id': 'Maaf', 'en': 'Sorry', 'ms': 'Maaf'},
      steps: [
        'Kepalkan tangan kanan dengan lembut lalu letakkan tepat di depan dada.',
        'Putar kepalan membuat lingkaran kecil searah jarum jam.',
      ],
    ),
    SignWord(
      conceptId: 'permisi',
      label: 'Permisi',
      gloss: 'PERMISI',
      unitId: 'unit_1',
      category: WordCategory.sapaan,
      handsRequired: 1,
      description: 'Telapak tangan menghadap samping, gerakkan menyamping ke depan dengan sopan.',
      coachingTip: 'Jaga telapak tetap rapat dan ayunkan perlahan ke depan.',
      iconKey: 'pan_tool',
      trajectoryPoints: [Offset(0.32, 0.62), Offset(0.50, 0.52), Offset(0.70, 0.48)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/permisi.mp4',
      localizedLabels: {'id': 'Permisi', 'en': 'Excuse Me', 'ms': 'Tumpang Lalu'},
      steps: [
        'Rapatkan kelima jari dengan posisi telapak miring di samping tubuh.',
        'Ayunkan perlahan melengkung ke arah depan dengan sikap sopan.',
      ],
    ),
    SignWord(
      conceptId: 'tolong',
      label: 'Tolong',
      gloss: 'TOLONG',
      unitId: 'unit_1',
      category: WordCategory.sapaan,
      handsRequired: 2,
      description: 'Kepalkan satu tangan di atas telapak tangan lain lalu angkat bersama ke atas.',
      coachingTip: 'Pastikan kedua tangan terlihat di tengah layar lalu angkat perlahan.',
      iconKey: 'support',
      trajectoryPoints: [Offset(0.56, 0.66), Offset(0.56, 0.50), Offset(0.56, 0.36)],
      secondaryTrajectoryPoints: [Offset(0.42, 0.70), Offset(0.42, 0.54), Offset(0.42, 0.40)],
      curvedTrajectory: false,
      localVideoAsset: 'assets/videos/bisindo/tolong.mp4',
      localizedLabels: {'id': 'Tolong', 'en': 'Help', 'ms': 'Tolong'},
      steps: [
        'Buka telapak tangan kiri menghadap atas sebagai alas di depan dada.',
        'Kepalkan tangan kanan dan tumpangkan di atas telapak tangan kiri.',
        'Angkat kedua tangan bersamaan lurus ke atas.',
      ],
    ),
    SignWord(
      conceptId: 'pagi',
      label: 'Pagi',
      gloss: 'PAGI',
      unitId: 'unit_1',
      category: WordCategory.sapaan,
      handsRequired: 2,
      description: 'Lengan bawah terangkat menyerupai matahari terbit dari balik lengan satunya.',
      coachingTip: 'Angkat tangan kanan perlahan ke atas seperti matahari terbit.',
      iconKey: 'wb_sunny',
      trajectoryPoints: [Offset(0.54, 0.68), Offset(0.62, 0.52), Offset(0.60, 0.34)],
      secondaryTrajectoryPoints: [Offset(0.34, 0.66), Offset(0.44, 0.66)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/pagi.mp4',
      localizedLabels: {'id': 'Pagi', 'en': 'Morning', 'ms': 'Pagi'},
      steps: [
        'Bentangkan lengan kiri mendatar di depan dada.',
        'Mulai tangan kanan dari bawah siku kiri.',
        'Angkat tangan kanan melengkung ke atas seperti matahari terbit.',
      ],
    ),

    // Unit 2: Keluarga & Identitas (7 kata)
    SignWord(
      conceptId: 'saya',
      label: 'Saya',
      gloss: 'SAYA',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 1,
      description: 'Arahkan telunjuk atau telapak tangan menuju dada sendiri.',
      coachingTip: 'Sentuh ringan atau arahkan tangan tepat ke tengah dada.',
      iconKey: 'person',
      trajectoryPoints: [Offset(0.62, 0.55), Offset(0.54, 0.56), Offset(0.48, 0.58)],
      curvedTrajectory: false,
      allowHoldGesture: true,
      localVideoAsset: 'assets/videos/bisindo/saya.mp4',
      localizedLabels: {'id': 'Saya', 'en': 'I / Me', 'ms': 'Saya'},
      steps: [
        'Acungkan jari telunjuk tangan kanan, tekuk jari lainnya.',
        'Tarik lurus mengarah tepat ke tengah dada sendiri.',
      ],
    ),
    SignWord(
      conceptId: 'teman',
      label: 'Teman',
      gloss: 'TEMAN',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 2,
      description: 'Kaitkan kedua jari telunjuk saling bergantian di depan dada.',
      coachingTip: 'Tautkan kedua jari telunjuk di depan dada dengan jelas.',
      iconKey: 'group',
      trajectoryPoints: [Offset(0.64, 0.54), Offset(0.54, 0.50), Offset(0.58, 0.58)],
      secondaryTrajectoryPoints: [Offset(0.36, 0.54), Offset(0.46, 0.58), Offset(0.42, 0.50)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/teman.mp4',
      localizedLabels: {'id': 'Teman', 'en': 'Friend', 'ms': 'Kawan'},
      steps: [
        'Tekuk kedua jari telunjuk kanan dan kiri membentuk kait.',
        'Tautkan kedua telunjuk di depan dada lalu putar posisi atas-bawah bergantian.',
      ],
    ),
    SignWord(
      conceptId: 'keluarga',
      label: 'Keluarga',
      gloss: 'KELUARGA',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 2,
      description: 'Kedua tangan membentuk setengah lingkaran ke depan hingga bertemu.',
      coachingTip: 'Buka kedua tangan ke samping lalu satukan melingkar ke depan.',
      iconKey: 'family_restroom',
      trajectoryPoints: [Offset(0.54, 0.52), Offset(0.72, 0.56), Offset(0.56, 0.66)],
      secondaryTrajectoryPoints: [Offset(0.46, 0.52), Offset(0.28, 0.56), Offset(0.44, 0.66)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/keluarga.mp4',
      localizedLabels: {'id': 'Keluarga', 'en': 'Family', 'ms': 'Keluarga'},
      steps: [
        'Bentuk huruf C dengan kedua tangan sejajar di depan dada.',
        'Gerakkan kedua tangan melebar keluar melingkar hingga saling bertemu di depan.',
      ],
    ),
    SignWord(
      conceptId: 'ibu',
      label: 'Ibu',
      gloss: 'IBU',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 1,
      description: 'Sentuhkan ibu jari di dagu atau pipi bawah dengan jari terbuka.',
      coachingTip: 'Posisikan ibu jari dekat area dagu agar mudah dikenali.',
      iconKey: 'face_3',
      trajectoryPoints: [Offset(0.58, 0.52), Offset(0.52, 0.42), Offset(0.48, 0.34)],
      curvedTrajectory: true,
      allowHoldGesture: true,
      localVideoAsset: 'assets/videos/bisindo/ibu.mp4',
      localizedLabels: {'id': 'Ibu', 'en': 'Mother', 'ms': 'Ibu'},
      steps: [
        'Buka kelima jari tangan kanan selebar-lebarnya.',
        'Tempelkan ujung ibu jari di dagu atau pipi bawah lalu ayunkan ringan.',
      ],
    ),
    SignWord(
      conceptId: 'ayah',
      label: 'Ayah',
      gloss: 'AYAH',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 1,
      description: 'Sentuhkan ibu jari di area dahi dengan jari lainnya terbuka.',
      coachingTip: 'Angkat tangan sejajar dahi dan tahan sebentar.',
      iconKey: 'face_6',
      trajectoryPoints: [Offset(0.58, 0.45), Offset(0.52, 0.34), Offset(0.48, 0.26)],
      curvedTrajectory: true,
      allowHoldGesture: true,
      localVideoAsset: 'assets/videos/bisindo/ayah.mp4',
      localizedLabels: {'id': 'Ayah', 'en': 'Father', 'ms': 'Bapa'},
      steps: [
        'Buka kelima jari tangan kanan selebar-lebarnya.',
        'Sentuhkan ibu jari di area dahi dengan jari lain mengarah ke atas.',
      ],
    ),
    SignWord(
      conceptId: 'nama',
      label: 'Nama',
      gloss: 'NAMA',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 2,
      description: 'Ketukkan jari telunjuk dan tengah kanan di atas jari kiri secara menyilang.',
      coachingTip: 'Silangkan jari dua kali di depan dada.',
      iconKey: 'badge',
      trajectoryPoints: [Offset(0.64, 0.48), Offset(0.54, 0.56), Offset(0.60, 0.48)],
      secondaryTrajectoryPoints: [Offset(0.38, 0.58), Offset(0.46, 0.58)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/nama.mp4',
      localizedLabels: {'id': 'Nama', 'en': 'Name', 'ms': 'Nama'},
      steps: [
        'Luruskan jari telunjuk dan jari tengah pada kedua tangan.',
        'Ketukkan jari kanan menyilang di atas jari kiri dua kali.',
      ],
    ),
    SignWord(
      conceptId: 'belajar',
      label: 'Belajar',
      gloss: 'BELAJAR',
      unitId: 'unit_2',
      category: WordCategory.keluarga,
      handsRequired: 2,
      description: 'Gerakkan jari dari telapak tangan terbuka menuju dahi seolah menyerap ilmu.',
      coachingTip: 'Arahkan gerakan tangan dari depan dada naik ke arah dahi.',
      iconKey: 'school',
      trajectoryPoints: [Offset(0.54, 0.64), Offset(0.56, 0.46), Offset(0.54, 0.28)],
      secondaryTrajectoryPoints: [Offset(0.36, 0.66), Offset(0.44, 0.66)],
      curvedTrajectory: false,
      localVideoAsset: 'assets/videos/bisindo/belajar.mp4',
      localizedLabels: {'id': 'Belajar', 'en': 'Learn', 'ms': 'Belajar'},
      steps: [
        'Buka telapak tangan kiri menghadap atas sebagai buku di depan dada.',
        'Ambil gerakan dari telapak kiri dengan tangan kanan lalu kuncupkan jari.',
        'Angkat tangan kanan naik lurus menuju dahi.',
      ],
    ),

    // Unit 3: Kampus & Layanan Publik (7 kata)
    SignWord(
      conceptId: 'apa',
      label: 'Apa',
      gloss: 'APA',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 2,
      description: 'Buka kedua telapak tangan ke atas lalu goyangkan ringan ke samping + angkat alis.',
      coachingTip: 'Angkat sedikit alis (NMM Tanya) sambil membuka telapak tangan.',
      iconKey: 'help',
      trajectoryPoints: [Offset(0.58, 0.58), Offset(0.68, 0.52), Offset(0.62, 0.60)],
      secondaryTrajectoryPoints: [Offset(0.42, 0.58), Offset(0.32, 0.52), Offset(0.38, 0.60)],
      expectedNmm: NmmMarker.question,
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/apa.mp4',
      localizedLabels: {'id': 'Apa', 'en': 'What', 'ms': 'Apa'},
      steps: [
        'Buka kedua telapak tangan menghadap atas di depan dada.',
        'Putar kedua tangan ringan ke samping sambil menaikkan alis.',
      ],
    ),
    SignWord(
      conceptId: 'dimana',
      label: 'Di Mana',
      gloss: 'DIMANA',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 1,
      description: 'Angkat jari telunjuk menghadap atas lalu goyangkan kanan-kiri + ekspresi tanya.',
      coachingTip: 'Goyangkan telunjuk kiri-kanan dan angkat alis untuk tanda tanya.',
      iconKey: 'location_on',
      trajectoryPoints: [Offset(0.38, 0.46), Offset(0.52, 0.46), Offset(0.64, 0.46)],
      expectedNmm: NmmMarker.question,
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/dimana.mp4',
      localizedLabels: {'id': 'Di Mana', 'en': 'Where', 'ms': 'Di Mana'},
      steps: [
        'Acungkan jari telunjuk kanan ke atas setinggi bahu.',
        'Goyangkan telunjuk ke kiri dan kanan sambil mengangkat alis bertanya.',
      ],
    ),
    SignWord(
      conceptId: 'kapan',
      label: 'Kapan',
      gloss: 'KAPAN',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 2,
      description: 'Putar jari telunjuk memutari telunjuk tangan lainnya lalu berhenti menunjuk + alis naik.',
      coachingTip: 'Buat lingkaran kecil dengan telunjuk kanan sebelum menunjuk.',
      iconKey: 'schedule',
      trajectoryPoints: [Offset(0.56, 0.50), Offset(0.64, 0.44), Offset(0.62, 0.58), Offset(0.52, 0.54)],
      secondaryTrajectoryPoints: [Offset(0.42, 0.58), Offset(0.44, 0.54)],
      expectedNmm: NmmMarker.question,
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/kapan.mp4',
      localizedLabels: {'id': 'Kapan', 'en': 'When', 'ms': 'Bila'},
      steps: [
        'Tahan jari telunjuk kiri diam tegak di depan dada.',
        'Putar telunjuk kanan mengelilingi ujung telunjuk kiri lalu berhenti menunjuk.',
        'Sertai dengan alis terangkat menandakan pertanyaan.',
      ],
    ),
    SignWord(
      conceptId: 'siapa',
      label: 'Siapa',
      gloss: 'SIAPA',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 1,
      description: 'Putar jari telunjuk di dekat dagu atau bibir disertai ekspresi bertanya.',
      coachingTip: 'Goyangkan telunjuk di dekat dagu dan condongkan kepala sedikit.',
      iconKey: 'person_search',
      trajectoryPoints: [Offset(0.46, 0.42), Offset(0.54, 0.36), Offset(0.50, 0.44)],
      expectedNmm: NmmMarker.question,
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/siapa.mp4',
      localizedLabels: {'id': 'Siapa', 'en': 'Who', 'ms': 'Siapa'},
      steps: [
        'Tekuk ringan jari telunjuk di dekat dagu.',
        'Ayunkan ujung jari ke atas-bawah di area dagu dengan alis naik.',
      ],
    ),
    SignWord(
      conceptId: 'cari',
      label: 'Cari',
      gloss: 'CARI',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 1,
      description: 'Bentuk huruf C di depan wajah lalu putar perlahan seperti kaca pembesar.',
      coachingTip: 'Gerakkan tangan melingkar di depan area wajah/dada atas.',
      iconKey: 'search',
      trajectoryPoints: [Offset(0.42, 0.42), Offset(0.58, 0.36), Offset(0.58, 0.52), Offset(0.42, 0.42)],
      curvedTrajectory: true,
      localVideoAsset: 'assets/videos/bisindo/cari.mp4',
      localizedLabels: {'id': 'Cari', 'en': 'Search', 'ms': 'Cari'},
      steps: [
        'Lengkungkan jari tangan kanan membentuk huruf C di depan wajah.',
        'Putar perlahan membentuk lingkaran seolah melihat melalui kaca pembesar.',
      ],
    ),
    SignWord(
      conceptId: 'berangkat',
      label: 'Berangkat',
      gloss: 'BERANGKAT',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 1,
      description: 'Dorong tangan dari posisi dekat tubuh maju cepat ke depan.',
      coachingTip: 'Mulai dari depan pinggang/dada lalu dorong lurus ke depan.',
      iconKey: 'directions_transit',
      trajectoryPoints: [Offset(0.40, 0.60), Offset(0.55, 0.52), Offset(0.72, 0.44)],
      curvedTrajectory: false,
      isForwardPush: true,
      localVideoAsset: 'assets/videos/bisindo/berangkat.mp4',
      localizedLabels: {'id': 'Berangkat', 'en': 'Go / Leave', 'ms': 'Pergi'},
      steps: [
        'Rapatkan telapak tangan kanan tegak di depan dada/pinggang.',
        'Dorong telapak lurus dan tegas maju ke arah depan.',
      ],
    ),
    SignWord(
      conceptId: 'datang',
      label: 'Datang',
      gloss: 'DATANG',
      unitId: 'unit_3',
      category: WordCategory.layanan,
      handsRequired: 1,
      description: 'Arahkan telunjuk dari luar mendekat ke arah tubuh.',
      coachingTip: 'Tarik tangan dari kanan luar menuju depan dada.',
      iconKey: 'login',
      trajectoryPoints: [Offset(0.72, 0.44), Offset(0.56, 0.52), Offset(0.40, 0.58)],
      curvedTrajectory: false,
      localVideoAsset: 'assets/videos/bisindo/datang.mp4',
      localizedLabels: {'id': 'Datang', 'en': 'Come', 'ms': 'Datang'},
      steps: [
        'Acungkan telunjuk kanan menjauh di depan atas tubuh.',
        'Tarik lurus mengarah mendekat ke depan dada sambil menekuk telunjuk.',
      ],
    ),
  ];

  static SignWord findById(String id) {
    return allWords.firstWhere(
      (w) => w.conceptId == id,
      orElse: () => allWords.first,
    );
  }

  static SignWord? findByLabelOrGloss(String query) {
    return SignSystemCatalog.findByLabelOrGloss(query, signSystemId: 'bisindo');
  }

  static List<LearningUnit> get units => [
        LearningUnit(
          id: 'unit_1',
          number: 1,
          title: 'Sapaan Dasar',
          subtitle: 'Salam sopan di kampus & transportasi',
          words: allWords.where((w) => w.unitId == 'unit_1').toList(),
          bossScenario: const RoleplayScenario(
            id: 'boss_krl',
            title: 'Boss: Loket KRL',
            npcRole: 'Petugas KRL',
            locationTag: 'Stasiun Jabodetabek',
            iconKey: 'train',
            xpReward: 45,
            steps: [
              RoleplayStep(
                npcPrompt: 'Selamat pagi! Ada yang bisa dibantu?',
                expectedWordId: 'permisi',
                hint: 'Mulai dengan isyarat "Permisi" dengan sopan.',
              ),
              RoleplayStep(
                npcPrompt: 'Silakan, mau tanya apa?',
                expectedWordId: 'dimana',
                expectedNmm: NmmMarker.question,
                hint: 'Tunjukkan "Di Mana" disertai alis terangkat (NMM Tanya).',
              ),
              RoleplayStep(
                npcPrompt: 'Peron jalur 2 ada di sebelah kiri.',
                expectedWordId: 'terima_kasih',
                hint: 'Akhiri percakapan dengan "Terima Kasih".',
              ),
            ],
          ),
        ),
        LearningUnit(
          id: 'unit_2',
          number: 2,
          title: 'Keluarga & Identitas',
          subtitle: 'Perkenalan diri di kelas & komunitas',
          words: allWords.where((w) => w.unitId == 'unit_2').toList(),
          bossScenario: const RoleplayScenario(
            id: 'boss_kampus',
            title: 'Boss: Kelas Inklusif',
            npcRole: 'Teman Kelas',
            locationTag: 'Kampus Jakarta-Jabar',
            iconKey: 'school',
            xpReward: 50,
            steps: [
              RoleplayStep(
                npcPrompt: 'Hai, kenalan yuk! Siapa namamu?',
                expectedWordId: 'saya',
                hint: 'Tunjukkan isyarat "Saya" terlebih dahulu.',
              ),
              RoleplayStep(
                npcPrompt: 'Senang bertemu! Kamu mahasiswa baru?',
                expectedWordId: 'belajar',
                hint: 'Lanjutkan dengan isyarat "Belajar".',
              ),
              RoleplayStep(
                npcPrompt: 'Ayo duduk bareng!',
                expectedWordId: 'teman',
                hint: 'Tunjukkan isyarat "Teman".',
              ),
            ],
          ),
        ),
        LearningUnit(
          id: 'unit_3',
          number: 3,
          title: 'Layanan Publik',
          subtitle: 'Bertanya arah, waktu, & bantuan darurat',
          words: allWords.where((w) => w.unitId == 'unit_3').toList(),
          bossScenario: const RoleplayScenario(
            id: 'boss_apotek',
            title: 'Boss: Loket Puskesmas',
            npcRole: 'Petugas Loket',
            locationTag: 'Puskesmas / Apotek',
            iconKey: 'local_hospital',
            xpReward: 60,
            steps: [
              RoleplayStep(
                npcPrompt: 'Halo, ada keperluan apa hari ini?',
                expectedWordId: 'cari',
                hint: 'Tunjukkan isyarat "Cari" untuk menanyakan loket/ruang.',
              ),
              RoleplayStep(
                npcPrompt: 'Antrian poli sedang dibuka. Mau tanya jadwal?',
                expectedWordId: 'kapan',
                expectedNmm: NmmMarker.question,
                hint: 'Peragakan "Kapan" dengan ekspresi tanya (NMM).',
              ),
              RoleplayStep(
                npcPrompt: 'Nomor 14 dipanggil sekarang, ya.',
                expectedWordId: 'terima_kasih',
                hint: 'Ucapkan "Terima Kasih" dalam BISINDO.',
              ),
            ],
          ),
        ),
      ];
}
