import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_word.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class HomeLearningPathScreen extends StatefulWidget {
  final bool embedded;

  const HomeLearningPathScreen({super.key, this.embedded = false});

  @override
  State<HomeLearningPathScreen> createState() => _HomeLearningPathScreenState();
}

sealed class _PathEntry {
  final int unitIndex;
  final double estimatedHeight;

  const _PathEntry(this.unitIndex, this.estimatedHeight);
}

class _UnitDividerEntry extends _PathEntry {
  final LearningUnit unit;
  final bool unlocked;

  const _UnitDividerEntry(int unitIndex, this.unit, this.unlocked)
      : super(unitIndex, 96.0);
}

class _WordNodeEntry extends _PathEntry {
  final BisindoWord word;
  final int wordIndex;
  final bool isUnlocked;
  final bool isCompleted;
  final bool isActive;

  const _WordNodeEntry({
    required int unitIndex,
    required this.word,
    required this.wordIndex,
    required this.isUnlocked,
    required this.isCompleted,
    required this.isActive,
  }) : super(unitIndex, isActive ? 156.0 : 128.0);
}

class _BossNodeEntry extends _PathEntry {
  final RoleplayScenario scenario;
  final bool unlocked;
  final bool completed;

  const _BossNodeEntry({
    required int unitIndex,
    required this.scenario,
    required this.unlocked,
    required this.completed,
  }) : super(unitIndex, 134.0);
}

class _HomeLearningPathScreenState extends State<HomeLearningPathScreen> {
  static const List<double> _windingOffsets = [
    -36,
    36,
    -24,
    38,
    -32,
    32,
    0,
  ];

  final ScrollController _scrollController = ScrollController();
  int _visibleUnitIndex = 0;
  List<double> _unitStartOffsets = const [0.0];

  @override
  void initState() {
    super.initState();
    _visibleUnitIndex = context.read<AppState>().selectedUnitIndex;
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset + 80;
    var nextUnit = 0;
    for (var i = 0; i < _unitStartOffsets.length; i++) {
      if (offset >= _unitStartOffsets[i]) {
        nextUnit = i;
      }
    }
    if (nextUnit != _visibleUnitIndex) {
      setState(() => _visibleUnitIndex = nextUnit);
    }
  }

  String? _findActiveWordIdInUnit(LearningUnit unit, AppState appState) {
    for (final word in unit.words) {
      if (appState.isWordUnlocked(word.id) &&
          !appState.isWordCompleted(word.id)) {
        return word.id;
      }
    }
    return null;
  }

  void _jumpToUnit(int unitIndex, AppState appState) {
    final units = appState.activeUnits;
    if (unitIndex >= 0 && unitIndex < units.length) {
      if (appState.isUnitUnlocked(unitIndex)) {
        appState.selectUnit(unitIndex);
      }
      setState(() => _visibleUnitIndex = unitIndex);
      if (_scrollController.hasClients && unitIndex < _unitStartOffsets.length) {
        final maxScroll = _scrollController.position.maxScrollExtent;
        final target = _unitStartOffsets[unitIndex].clamp(0.0, maxScroll);
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  void _showUnitListSheet(BuildContext context, AppState appState) {
    HapticFeedback.selectionClick();
    final units = appState.activeUnits;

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
                    selected: _visibleUnitIndex == i,
                    completedWords: appState.completedCountInUnit(units[i]),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _jumpToUnit(i, appState);
                    },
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
    final units = appState.activeUnits;
    final stickyUnit =
        units[_visibleUnitIndex.clamp(0, units.length - 1)];

    // Flatten ALL units into a lazy-renderable infinite vertical path
    final entries = <_PathEntry>[];
    final startOffsets = <double>[];
    var runningY = 0.0;

    for (var uIdx = 0; uIdx < units.length; uIdx++) {
      startOffsets.add(runningY);
      final unit = units[uIdx];
      final unitUnlocked = appState.isUnitUnlocked(uIdx);
      final activeWordId = _findActiveWordIdInUnit(unit, appState);

      if (uIdx > 0) {
        final divider = _UnitDividerEntry(uIdx, unit, unitUnlocked);
        entries.add(divider);
        runningY += divider.estimatedHeight;
      }

      for (var wIdx = 0; wIdx < unit.words.length; wIdx++) {
        final word = unit.words[wIdx];
        final node = _WordNodeEntry(
          unitIndex: uIdx,
          word: word,
          wordIndex: wIdx,
          isUnlocked: appState.isWordUnlocked(word.id),
          isCompleted: appState.isWordCompleted(word.id),
          isActive: word.id == activeWordId,
        );
        entries.add(node);
        runningY += node.estimatedHeight;
      }

      final boss = _BossNodeEntry(
        unitIndex: uIdx,
        scenario: unit.bossScenario,
        unlocked: appState.isBossUnlocked(unit),
        completed: appState.isBossCompleted(unit),
      );
      entries.add(boss);
      runningY += boss.estimatedHeight;
    }
    _unitStartOffsets = startOffsets;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        top: !widget.embedded,
        bottom: false,
        child: Column(
          children: [
            if (!widget.embedded) const IsyaraGamifiedHeader(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _UnitBannerCard(
                unit: stickyUnit,
                onOpenUnitList: () => _showUnitListSheet(context, appState),
                onOpenDictionary: () =>
                    Navigator.pushNamed(context, '/kamus'),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return RepaintBoundary(
                    child: switch (entry) {
                      _UnitDividerEntry d => Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 20),
                          child: _UnitDividerRow(
                            unit: d.unit,
                            unlocked: d.unlocked,
                          ),
                        ),
                      _WordNodeEntry w => Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Center(
                            child: Transform.translate(
                              offset: Offset(
                                _windingOffsets[w.wordIndex % _windingOffsets.length],
                                0,
                              ),
                              child: _LessonCircleNode(
                                word: w.word,
                                index: w.wordIndex,
                                isCompleted: w.isCompleted,
                                isUnlocked: w.isUnlocked,
                                isActive: w.isActive,
                                onTap: w.isUnlocked
                                    ? () => Navigator.pushNamed(
                                          context,
                                          '/lesson-demo',
                                          arguments: w.word,
                                        )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      _BossNodeEntry b => Padding(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: _BossLevelNode(
                            scenario: b.scenario,
                            unlocked: b.unlocked,
                            completed: b.completed,
                          ),
                        ),
                    },
                  );
                },
              ),
            ),
            if (!widget.embedded) const IsyaraBottomNav(activeIndex: 0),
          ],
        ),
      ),
    );
  }
}

class _UnitDividerRow extends StatelessWidget {
  final LearningUnit unit;
  final bool unlocked;

  const _UnitDividerRow({
    required this.unit,
    required this.unlocked,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Row(
      children: [
        Expanded(child: Container(height: 2, color: p.outline)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!unlocked) ...[
                Icon(Icons.lock_rounded, size: 15, color: p.disabled),
                const SizedBox(width: 6),
              ],
              Text(
                'Unit ${unit.number} • ${unit.title}',
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontFamilyFallback: const ['Nunito'],
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: unlocked ? p.onSurface : p.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: Container(height: 2, color: p.outline)),
      ],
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
                          fontFamilyFallback: const ['Nunito'],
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
