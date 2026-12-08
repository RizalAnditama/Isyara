import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class HomeLearningPathScreen extends StatelessWidget {
  const HomeLearningPathScreen({super.key});

  String? _findActiveWordIdInUnit(LearningUnit unit, AppState appState) {
    for (final word in unit.words) {
      if (appState.isWordUnlocked(word.id) && !appState.isWordCompleted(word.id)) {
        return word.id;
      }
    }
    return null;
  }

  void _showUnitListSheet(BuildContext context, AppState appState) {
    HapticFeedback.selectionClick();
    final units = BisindoCurriculum.units;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: IsyaraPalette.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final p = IsyaraPalette.of(sheetCtx);
        final textTheme = Theme.of(sheetCtx).textTheme;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Daftar Unit',
                  style: textTheme.headlineSmall?.copyWith(color: p.onSurface),
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < units.length; i++) ...[
                  _UnitPickerTile(
                    unit: units[i],
                    unlocked: appState.isUnitUnlocked(i),
                    completed: appState.isUnitCompleted(i),
                    selected: appState.selectedUnitIndex == i,
                    completedWords: appState.completedCountInUnit(units[i]),
                    onTap: appState.isUnitUnlocked(i)
                        ? () {
                            appState.selectUnit(i);
                            Navigator.pop(sheetCtx);
                          }
                        : null,
                  ),
                  if (i < units.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final units = BisindoCurriculum.units;
    final activeUnitIndex =
        appState.selectedUnitIndex.clamp(0, units.length - 1);
    final unit = units[activeUnitIndex];
    final activeWordId = _findActiveWordIdInUnit(unit, appState);
    final nextUnitIndex = activeUnitIndex + 1;
    final hasNextUnit = nextUnitIndex < units.length;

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
                    _UnitBannerCard(
                      unit: unit,
                      onOpenUnitList: () =>
                          _showUnitListSheet(context, appState),
                      onOpenDictionary: () =>
                          Navigator.pushNamed(context, '/kamus'),
                    ),
                    const SizedBox(height: 24),
                    _UnitNodePath(
                      unit: unit,
                      activeWordId: activeWordId,
                      appState: appState,
                    ),
                    if (hasNextUnit) ...[
                      const SizedBox(height: 28),
                      _NextUnitTeaser(
                        nextUnit: units[nextUnitIndex],
                        unlocked: appState.isUnitUnlocked(nextUnitIndex),
                        onTap: () => appState.selectUnit(nextUnitIndex),
                      ),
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

class _UnitBannerCard extends StatelessWidget {
  final LearningUnit unit;
  final VoidCallback onOpenUnitList;
  final VoidCallback onOpenDictionary;

  const _UnitBannerCard({
    required this.unit,
    required this.onOpenUnitList,
    required this.onOpenDictionary,
  });

  (Color bg, Color fg, Color shadow) _colors(IsyaraPalette p) {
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
    final (bannerBg, bannerFg, bannerShadow) = _colors(p);

    return Semantics(
      button: true,
      label: 'Unit ${unit.number}: ${unit.title}, ketuk untuk daftar unit',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpenUnitList,
          borderRadius: BorderRadius.circular(20),
          child: Container(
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
                      Row(
                        mainAxisSize: MainAxisSize.min,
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
                          const SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: bannerFg.withValues(alpha: 0.85),
                          ),
                        ],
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
                  onPressed: onOpenDictionary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnitPickerTile extends StatelessWidget {
  final LearningUnit unit;
  final bool unlocked;
  final bool completed;
  final bool selected;
  final int completedWords;
  final VoidCallback? onTap;

  const _UnitPickerTile({
    required this.unit,
    required this.unlocked,
    required this.completed,
    required this.selected,
    required this.completedWords,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final total = unit.words.length;

    return Semantics(
      button: unlocked,
      selected: selected,
      enabled: unlocked,
      label: 'Unit ${unit.number}: ${unit.title}',
      child: IsyaraCard(
        backgroundColor: unlocked
            ? (selected ? p.primaryContainer : p.surface)
            : p.surfaceContainer,
        borderColor: selected ? p.primaryBright : p.outline,
        shadowColor: selected ? p.primaryShadow : p.outline,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: unlocked ? p.primary : p.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: unlocked ? p.primaryShadow : p.outline,
                  width: 2,
                ),
              ),
              child: Icon(
                unlocked
                    ? (completed
                        ? Icons.check_rounded
                        : Icons.sign_language_rounded)
                    : Icons.lock_rounded,
                color: unlocked ? p.onPrimary : p.disabled,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UNIT ${unit.number}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: unlocked
                          ? (selected ? p.onPrimaryContainer : p.secondary)
                          : p.disabled,
                    ),
                  ),
                  Text(
                    unit.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: unlocked
                              ? (selected ? p.onPrimaryContainer : p.onSurface)
                              : p.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (unlocked)
              Text(
                '$completedWords/$total',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: selected ? p.onPrimaryContainer : p.onSurfaceVariant,
                ),
              )
            else
              Icon(Icons.lock_rounded, color: p.disabled, size: 20),
          ],
        ),
      ),
    );
  }
}

class _UnitNodePath extends StatelessWidget {
  final LearningUnit unit;
  final String? activeWordId;
  final AppState appState;

  const _UnitNodePath({
    required this.unit,
    required this.activeWordId,
    required this.appState,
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

  @override
  Widget build(BuildContext context) {
    final bossUnlocked = appState.isBossUnlocked(unit);
    final bossCompleted = appState.isBossCompleted(unit);

    return Column(
      children: [
        for (var i = 0; i < unit.words.length; i++) ...[
          _buildWordRow(
            context: context,
            word: unit.words[i],
            index: i,
            isCompleted: appState.isWordCompleted(unit.words[i].id),
            isUnlocked: appState.isWordUnlocked(unit.words[i].id),
            isActive: unit.words[i].id == activeWordId,
          ),
          const SizedBox(height: 20),
        ],
        _BossLevelNode(
          scenario: unit.bossScenario,
          unlocked: bossUnlocked,
          completed: bossCompleted,
        ),
      ],
    );
  }

  Widget _buildWordRow({
    required BuildContext context,
    required BisindoWord word,
    required int index,
    required bool isCompleted,
    required bool isUnlocked,
    required bool isActive,
  }) {
    final offset = _windingOffsets[index % _windingOffsets.length];
    final node = _LessonCircleNode(
      word: word,
      index: index,
      isCompleted: isCompleted,
      isUnlocked: isUnlocked,
      isActive: isActive,
      onTap: isUnlocked
          ? () => Navigator.pushNamed(
                context,
                '/lesson-demo',
                arguments: word,
              )
          : null,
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
  final bool isUnlocked;
  final bool isActive;
  final VoidCallback? onTap;

  const _LessonCircleNode({
    required this.word,
    required this.index,
    required this.isCompleted,
    required this.isUnlocked,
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
    } else if (isActive || isUnlocked) {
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
      icon = Icons.lock_rounded;
    }

    final statusLabel = isCompleted
        ? 'Selesai'
        : (isUnlocked ? 'Mulai' : 'Terkunci');

    return Semantics(
      button: isUnlocked,
      enabled: isUnlocked,
      label: 'Pelajaran ${word.label}, $statusLabel',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isActive) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(14),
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
                color: isUnlocked ? p.onSurface : p.onSurfaceVariant,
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
  final bool unlocked;
  final bool completed;

  const _BossLevelNode({
    required this.scenario,
    required this.unlocked,
    required this.completed,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final Color bg = !unlocked
        ? p.surfaceContainer
        : (completed ? p.primaryBright : p.bee);
    final Color fg = !unlocked
        ? p.disabled
        : (completed ? p.onPrimaryBright : p.onBee);
    final Color shadow = !unlocked
        ? p.outline
        : (completed ? p.primaryShadow : p.streak);

    return Semantics(
      button: unlocked,
      enabled: unlocked,
      label: '${scenario.title}, ${unlocked ? "Terbuka" : "Terkunci"}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: unlocked
                  ? () => Navigator.pushNamed(
                        context,
                        '/boss-roleplay',
                        arguments: scenario,
                      )
                  : null,
              customBorder: const CircleBorder(),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: bg,
                  shape: BoxShape.circle,
                  border: !unlocked || p.isHighContrast
                      ? Border.all(color: p.outline, width: 2)
                      : null,
                  boxShadow: [
                    BoxShadow(
                      color: shadow,
                      offset: const Offset(0, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(
                  unlocked ? Icons.emoji_events_rounded : Icons.lock_rounded,
                  color: fg,
                  size: 32,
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
                color: unlocked ? p.onSurface : p.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NextUnitTeaser extends StatelessWidget {
  final LearningUnit nextUnit;
  final bool unlocked;
  final VoidCallback onTap;

  const _NextUnitTeaser({
    required this.nextUnit,
    required this.unlocked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final firstWord = nextUnit.words.first;

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Container(height: 2, color: p.outline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Unit ${nextUnit.number} • ${nextUnit.title}',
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
        const SizedBox(height: 16),
        Semantics(
          button: unlocked,
          enabled: unlocked,
          label: 'Unit ${nextUnit.number}: ${nextUnit.title}',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: unlocked ? onTap : null,
              customBorder: const CircleBorder(),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: unlocked ? p.secondary : p.surfaceContainer,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: unlocked ? p.secondaryShadow : p.outline,
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: unlocked ? p.secondaryShadow : p.outline,
                      offset: const Offset(0, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(
                  unlocked
                      ? isyaraIconFromKey(firstWord.iconKey)
                      : Icons.lock_rounded,
                  color: unlocked ? p.onSecondary : p.disabled,
                  size: 30,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          firstWord.label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: unlocked ? p.onSurface : p.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
