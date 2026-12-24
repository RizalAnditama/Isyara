import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class StreakScreen extends StatelessWidget {
  const StreakScreen({super.key});

  static const List<String> _weekDayLabels = [
    'Sn',
    'Sl',
    'Rb',
    'Km',
    'Jm',
    'Sb',
    'Mg',
  ];

  static const List<String> _monthNames = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  String _isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final textTheme = Theme.of(context).textTheme;

    final streak = appState.streak;
    final activeDates = appState.activePracticeDates;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final todayIso = _isoDate(todayDate);

    // Current week starting Monday (weekday 1..7)
    final monday = todayDate.subtract(Duration(days: todayDate.weekday - 1));
    final firstOfMonth = DateTime(todayDate.year, todayDate.month, 1);
    final daysInMonth = DateTime(todayDate.year, todayDate.month + 1, 0).day;
    final leadingBlanks = firstOfMonth.weekday - 1;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Kembali',
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Streak',
                    style: textTheme.headlineSmall?.copyWith(color: p.onSurface),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Minimalist Duolingo Flame Hero
                    Column(
                      children: [
                        Icon(
                          Icons.local_fire_department_rounded,
                          size: 88,
                          color: streak > 0 ? p.streak : p.disabled,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$streak',
                          style: TextStyle(
                            fontFamily: 'Fredoka',
                            fontFamilyFallback: const ['Nunito'],
                            fontSize: 48,
                            height: 1.05,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: streak > 0 ? p.streak : p.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Hari Streak',
                          style: textTheme.titleMedium?.copyWith(
                            color: p.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // 7-Day Week Strip
                    IsyaraCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 16,
                      ),
                      child: Row(
                        children: List.generate(7, (i) {
                          final day = monday.add(Duration(days: i));
                          final iso = _isoDate(day);
                          final isDone = activeDates.contains(iso);
                          final isToday = iso == todayIso;

                          return Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _weekDayLabels[i],
                                  style: textTheme.labelSmall?.copyWith(
                                    color: isToday || isDone
                                        ? p.streak
                                        : p.onSurfaceVariant,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: isDone
                                        ? p.streak
                                        : (isToday
                                            ? p.surface
                                            : p.surfaceContainer),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: (isDone || isToday)
                                          ? p.streak
                                          : p.outline,
                                      width: isToday ? 2.5 : 2,
                                    ),
                                  ),
                                  child: isDone
                                      ? Icon(
                                          Icons.check_rounded,
                                          size: 20,
                                          color: p.surface,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Compact Month Calendar
                    IsyaraCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${_monthNames[todayDate.month - 1]} ${todayDate.year}',
                            textAlign: TextAlign.center,
                            style: textTheme.titleMedium?.copyWith(
                              color: p.onSurface,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: _weekDayLabels
                                .map(
                                  (lbl) => Expanded(
                                    child: Text(
                                      lbl[0],
                                      textAlign: TextAlign.center,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: p.onSurfaceVariant,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 8),
                          ..._buildCalendarRows(
                            p: p,
                            year: todayDate.year,
                            month: todayDate.month,
                            daysInMonth: daysInMonth,
                            leadingBlanks: leadingBlanks,
                            todayIso: todayIso,
                            activeDates: activeDates,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: IsyaraTactileButton(
                label: 'Latihan',
                fullWidth: true,
                onPressed: () =>
                    Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildCalendarRows({
    required IsyaraPalette p,
    required int year,
    required int month,
    required int daysInMonth,
    required int leadingBlanks,
    required String todayIso,
    required Set<String> activeDates,
  }) {
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells / 7).ceil();
    final rows = <Widget>[];

    for (var r = 0; r < rowCount; r++) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: List.generate(7, (c) {
              final cellIdx = r * 7 + c;
              final dayNum = cellIdx - leadingBlanks + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const Expanded(child: SizedBox(height: 36));
              }

              final iso = _isoDate(DateTime(year, month, dayNum));
              final isDone = activeDates.contains(iso);
              final isToday = iso == todayIso;

              return Expanded(
                child: Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDone ? p.streak : Colors.transparent,
                      shape: BoxShape.circle,
                      border: isToday && !isDone
                          ? Border.all(color: p.secondary, width: 2)
                          : null,
                    ),
                    child: Text(
                      '$dayNum',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isDone
                            ? p.surface
                            : (isToday ? p.secondary : p.onSurface),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      );
    }

    return rows;
  }
}
