import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../services/tts_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class HomeLearningPathScreen extends StatelessWidget {
  const HomeLearningPathScreen({super.key});

  String? _findActiveWordId(Set<String> completedIds) {
    for (final unit in BisindoCurriculum.units) {
      for (final word in unit.words) {
        if (!completedIds.contains(word.id)) {
          return word.id;
        }
      }
    }
    return null;
  }

  void _openEmergencyPassport(BuildContext context) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const _DeafEmergencyPassportModal(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final completedIds = appState.completedWordIds;
    final activeWordId = _findActiveWordId(completedIds);
    final units = BisindoCurriculum.units;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const IsyaraGamifiedHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _EmergencyPassportTopCard(
                      onOpen: () => _openEmergencyPassport(context),
                    ),
                    const SizedBox(height: 20),
                    for (var uIdx = 0; uIdx < units.length; uIdx++) ...[
                      _UnitSection(
                        unit: units[uIdx],
                        completedIds: completedIds,
                        activeWordId: activeWordId,
                      ),
                      if (uIdx < units.length - 1) const SizedBox(height: 24),
                    ],
                  ],
                ),
              ),
            ),
            const IsyaraBottomNav(activeIndex: 0),
          ],
        ),
      ),
    );
  }
}

class _EmergencyPassportTopCard extends StatelessWidget {
  final VoidCallback onOpen;

  const _EmergencyPassportTopCard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return IsyaraCard(
      backgroundColor: p.errorContainer,
      borderColor: p.error,
      shadowColor: p.errorShadow,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onOpen,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: p.error,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.health_and_safety_rounded,
              color: p.onError,
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kartu Darurat Tuli',
                  style: TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: p.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Layar besar offline + suara bantuan instan',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.error, width: 2),
            ),
            alignment: Alignment.center,
            child: Text(
              'BUKA',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: p.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitSection extends StatelessWidget {
  final LearningUnit unit;
  final Set<String> completedIds;
  final String? activeWordId;

  const _UnitSection({
    required this.unit,
    required this.completedIds,
    required this.activeWordId,
  });

  static const List<double> _windingOffsets = [
    -36,
    36,
    -24,
    38,
    -32,
    32,
    0,
  ];

  (Color bg, Color fg, Color shadow) _bannerColors(IsyaraPalette p) {
    switch (unit.number) {
      case 1:
        return (p.primaryBright, p.onPrimaryBright, p.primaryShadow);
      case 2:
        return (p.secondary, p.onSecondary, p.secondaryShadow);
      default:
        return (p.beetle, p.onBeetle, p.outline);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final (bannerBg, bannerFg, bannerShadow) = _bannerColors(p);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unit.number > 1) ...[
          Row(
            children: [
              Expanded(child: Container(height: 2, color: p.outline)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Unit ${unit.number} • ${unit.title}',
                  style: TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(child: Container(height: 2, color: p.outline)),
            ],
          ),
          const SizedBox(height: 14),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: bannerBg,
            borderRadius: BorderRadius.circular(20),
            border: p.isHighContrast
                ? Border.all(color: p.outline, width: 2)
                : null,
            boxShadow: [
              BoxShadow(
                color: bannerShadow,
                offset: const Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'UNIT ${unit.number}',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: bannerFg.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unit.title,
                      style: TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: bannerFg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unit.subtitle,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: bannerFg.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              IsyaraIconButton(
                icon: Icons.menu_book_rounded,
                semanticLabel: 'Panduan Unit ${unit.number}',
                backgroundColor: p.surface,
                iconColor: p.primary,
                borderColor: bannerShadow,
                onPressed: () => Navigator.pushNamed(context, '/kamus'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Column(
          children: [
            for (var i = 0; i < unit.words.length; i++) ...[
              _buildWordRow(
                context: context,
                word: unit.words[i],
                index: i,
                isCompleted: completedIds.contains(unit.words[i].id),
                isActive: unit.words[i].id == activeWordId,
              ),
              const SizedBox(height: 20),
            ],
            _BossLevelNode(scenario: unit.bossScenario),
          ],
        ),
      ],
    );
  }

  Widget _buildWordRow({
    required BuildContext context,
    required BisindoWord word,
    required int index,
    required bool isCompleted,
    required bool isActive,
  }) {
    final offset = _windingOffsets[index % _windingOffsets.length];
    final node = _LessonCircleNode(
      word: word,
      index: index,
      isCompleted: isCompleted,
      isActive: isActive,
      onTap: () => Navigator.pushNamed(
        context,
        '/lesson-demo',
        arguments: word,
      ),
    );

    if (isActive) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(child: node),
            const SizedBox(width: 18),
            const IsyaraMascotAvatar(size: 84),
          ],
        ),
      );
    }

    return Center(
      child: Transform.translate(
        offset: Offset(offset, 0),
        child: node,
      ),
    );
  }
}

class _LessonCircleNode extends StatelessWidget {
  final BisindoWord word;
  final int index;
  final bool isCompleted;
  final bool isActive;
  final VoidCallback onTap;

  const _LessonCircleNode({
    required this.word,
    required this.index,
    required this.isCompleted,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final double diameter = isActive ? 76 : 72;

    late final Color bgColor;
    late final Color fgColor;
    late final Color shadowColor;
    late final Color? borderColor;
    late final IconData icon;

    if (isCompleted) {
      bgColor = p.primaryBright;
      fgColor = p.onPrimaryBright;
      shadowColor = p.primaryShadow;
      borderColor = p.isHighContrast ? p.outline : null;
      icon = index.isOdd ? Icons.star_rounded : Icons.check_rounded;
    } else if (isActive) {
      bgColor = p.primary;
      fgColor = p.onPrimary;
      shadowColor = p.primaryShadow;
      borderColor = p.isHighContrast ? p.outline : null;
      icon = isyaraIconFromKey(word.iconKey);
    } else {
      bgColor = p.surfaceContainer;
      fgColor = p.disabled;
      shadowColor = p.outline;
      borderColor = p.outline;
      icon = Icons.lock_outline_rounded;
    }

    final statusLabel = isCompleted
        ? 'Selesai'
        : (isActive ? 'Mulai' : 'Terkunci, ketuk untuk berlatih');

    return Semantics(
      button: true,
      label: 'Pelajaran ${word.label}, $statusLabel',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isActive) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.outline, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: p.outline,
                    offset: const Offset(0, 3),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Text(
                'MULAI',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: p.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Container(
                width: diameter,
                height: diameter,
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                  border: borderColor != null
                      ? Border.all(color: borderColor, width: 2)
                      : null,
                  boxShadow: [
                    if (isActive)
                      BoxShadow(
                        color: p.primaryContainer,
                        spreadRadius: 5,
                        blurRadius: 0,
                      ),
                    BoxShadow(
                      color: shadowColor,
                      offset: const Offset(0, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(icon, color: fgColor, size: 32),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 132),
            child: Text(
              word.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: isActive ? 15 : 13,
                fontWeight: FontWeight.w800,
                color: (isCompleted || isActive)
                    ? p.onSurface
                    : p.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BossLevelNode extends StatelessWidget {
  final RoleplayScenario scenario;

  const _BossLevelNode({required this.scenario});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: '${scenario.title}, hadiah ${scenario.xpReward} XP',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => Navigator.pushNamed(
                context,
                '/boss-roleplay',
                arguments: scenario,
              ),
              customBorder: const CircleBorder(),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: p.bee,
                  shape: BoxShape.circle,
                  border: p.isHighContrast
                      ? Border.all(color: p.outline, width: 2)
                      : null,
                  boxShadow: [
                    BoxShadow(
                      color: p.streak,
                      offset: const Offset(0, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.emoji_events_rounded,
                  color: p.onBee,
                  size: 34,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              scenario.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: p.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeafEmergencyPassportModal extends StatefulWidget {
  const _DeafEmergencyPassportModal();

  @override
  State<_DeafEmergencyPassportModal> createState() =>
      _DeafEmergencyPassportModalState();
}

class _DeafEmergencyPassportModalState
    extends State<_DeafEmergencyPassportModal> {
  static const String _mainMessage =
      'SAYA TEMAN TULI. Mohon berkomunikasi lewat layar ini.';

  String _activePhrase = _mainMessage;
  bool _speaking = false;

  Future<void> _speakEmergency(String text) async {
    setState(() {
      _activePhrase = text;
      _speaking = true;
    });
    HapticFeedback.heavyImpact();
    await context.read<TtsService>().speak(text, urgent: true);
    if (mounted) {
      setState(() => _speaking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.highContrast;
    const quickPhrases = [
      'Tolong panggilkan petugas terdekat.',
      'Saya butuh bantuan medis segera.',
      'Mohon ketik atau tulis pesan Anda di sini.',
    ];

    return Theme(
      data: IsyaraTheme.highContrast(),
      child: Scaffold(
        backgroundColor: p.surface,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.error,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.offline_bolt_rounded,
                              color: p.onError,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'KARTU DARURAT TULI • OFFLINE',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: p.onError,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IsyaraIconButton(
                      icon: Icons.close_rounded,
                      semanticLabel: 'Tutup Kartu Darurat',
                      backgroundColor: p.surfaceContainer,
                      iconColor: p.onSurface,
                      borderColor: p.outline,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: p.bee,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: p.outline, width: 3),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.sign_language_rounded,
                                  color: p.onBee,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'PASPOR KOMUNIKASI DARURAT',
                                    style: TextStyle(
                                      fontFamily: 'Nunito',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color: p.onBee,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _activePhrase,
                              style: TextStyle(
                                fontFamily: 'Fredoka',
                                fontSize: 28,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                color: p.onBee,
                              ),
                            ),
                            if (_activePhrase != _mainMessage) ...[
                              const SizedBox(height: 12),
                              TextButton.icon(
                                onPressed: () =>
                                    setState(() => _activePhrase = _mainMessage),
                                icon: Icon(Icons.refresh_rounded, color: p.onBee),
                                label: Text(
                                  'Kembali ke pesan utama',
                                  style: TextStyle(
                                    color: p.onBee,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      IsyaraTactileButton(
                        label: _speaking
                            ? 'Memutar Suara Darurat...'
                            : 'Putar Suara Darurat (TTS)',
                        icon: Icons.volume_up_rounded,
                        backgroundColor: p.error,
                        shadowColor: p.errorShadow,
                        textColor: p.onError,
                        borderColor: p.outline,
                        fullWidth: true,
                        onPressed: () => _speakEmergency(_activePhrase),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Pesan Cepat untuk Ditunjukkan:',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: p.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final phrase in quickPhrases) ...[
                        IsyaraCard(
                          backgroundColor: p.surfaceContainer,
                          borderColor: p.outline,
                          shadowColor: p.outline,
                          onTap: () => _speakEmergency(phrase),
                          child: Row(
                            children: [
                              Icon(
                                Icons.record_voice_over_rounded,
                                color: p.secondary,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  phrase,
                                  style: TextStyle(
                                    fontFamily: 'Nunito',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: p.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
