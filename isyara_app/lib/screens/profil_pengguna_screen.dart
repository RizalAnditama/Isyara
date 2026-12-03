import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class ProfilPenggunaScreen extends StatelessWidget {
  const ProfilPenggunaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final textTheme = Theme.of(context).textTheme;
    final totalWords = BisindoCurriculum.allWords.length;
    final masteredWords = appState.completedWordIds.length;

    return Scaffold(
      backgroundColor: p.surface,
      bottomNavigationBar: const IsyaraBottomNav(activeIndex: 3),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const IsyaraGamifiedHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Identity Card
                    Semantics(
                      label: 'Identitas Pengguna',
                      child: Row(
                        children: [
                          const IsyaraMascotAvatar(size: 80),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Nadia Putri',
                                  style: textTheme.displaySmall?.copyWith(
                                    color: p.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '@nadiaputri • Level ${appState.level}',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: p.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // 2x2 Gamified Stat Grid (IntrinsicHeight prevents overflow at 150% scale)
                    Semantics(
                      label: 'Statistik Belajar',
                      child: Column(
                        children: [
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _StatCard(
                                    icon: Icons.local_fire_department_rounded,
                                    iconColor: p.streak,
                                    value: '${appState.streak}',
                                    label: 'Hari Streak',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _StatCard(
                                    icon: Icons.bolt_rounded,
                                    iconColor: p.bee,
                                    value: '${appState.xp}',
                                    label: 'Total XP',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _StatCard(
                                    icon: Icons.check_circle_rounded,
                                    iconColor: p.primary,
                                    value: '$masteredWords/$totalWords',
                                    label: 'Kosakata',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _StatCard(
                                    icon: Icons.emoji_events_rounded,
                                    iconColor: p.beetle,
                                    value: appState.leagueName,
                                    label: 'Liga',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Quick Access Rows
                    _QuickAccessRow(
                      icon: Icons.accessibility_new_rounded,
                      iconColor: p.secondary,
                      label: 'Pengaturan Aksesibilitas',
                      onTap: () =>
                          Navigator.pushNamed(context, '/aksesibilitas'),
                    ),
                    const SizedBox(height: 12),
                    _QuickAccessRow(
                      icon: Icons.sign_language_rounded,
                      iconColor: p.primary,
                      label: 'Kamus Dialek Pribadi',
                      onTap: () =>
                          Navigator.pushNamed(context, '/dialek-pribadi'),
                    ),
                    const SizedBox(height: 12),
                    _QuickAccessRow(
                      icon: Icons.graphic_eq_rounded,
                      iconColor: p.streak,
                      label: 'FeelSound Radar & Musik Taktil',
                      onTap: () => Navigator.pushNamed(context, '/feelsound'),
                    ),

                    const SizedBox(height: 24),

                    // Footer Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: p.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.outline, width: 2),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 18,
                            color: p.primary,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Isyara • AI4SDGs Lab Indonesia 2026 (Kelompok 24)',
                              textAlign: TextAlign.center,
                              style: textTheme.labelSmall?.copyWith(
                                color: p.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return IsyaraCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: textTheme.headlineSmall?.copyWith(
                    color: p.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: textTheme.labelSmall?.copyWith(
                    color: p.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAccessRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  const _QuickAccessRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: label,
      child: IsyaraCard(
        backgroundColor: p.surfaceContainer,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: textTheme.titleMedium?.copyWith(
                    color: p.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: p.onSurfaceVariant,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
