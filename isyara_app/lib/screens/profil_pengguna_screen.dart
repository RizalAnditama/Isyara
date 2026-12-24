import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class ProfilPenggunaScreen extends StatelessWidget {
  final bool embedded;

  const ProfilPenggunaScreen({super.key, this.embedded = false});

  Future<void> _logout(BuildContext context) async {
    await context.read<AppState>().logout();
    if (!context.mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/auth', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final textTheme = Theme.of(context).textTheme;
    final user = appState.currentUser;
    final catalogWords =
        SignSystemCatalog.wordsFor(appState.settings.signSystemId);
    final totalWords = catalogWords.length;
    final masteredWords = appState.completedWordIds
        .where((id) => catalogWords.any((w) => w.id == id))
        .length;

    final displayName = appState.isGuest
        ? 'Mode Offline (Tamu)'
        : ((user != null && user.name.isNotEmpty) ? user.name : 'Pengguna');
    final displayHandle = appState.isGuest
        ? 'Lokal • Level ${appState.level}'
        : ((user != null && user.username.isNotEmpty)
            ? '@${user.username} • Level ${appState.level}'
            : 'Level ${appState.level}');

    return Scaffold(
      backgroundColor: p.surface,
      bottomNavigationBar: embedded ? null : const IsyaraBottomNav(activeIndex: 3),
      body: SafeArea(
        top: !embedded,
        bottom: false,
        child: Column(
          children: [
            if (!embedded) const IsyaraGamifiedHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Real Logged-In Identity Card
                    Row(
                      children: [
                        Container(
                          width: 76,
                          height: 76,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.primaryContainer,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.primaryBright, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: p.primaryShadow,
                                offset: const Offset(0, 4),
                                blurRadius: 0,
                              ),
                            ],
                          ),
                          child: Text(
                            user?.initials ?? 'I',
                            style: TextStyle(
                              fontFamily: 'Fredoka',
                              fontFamilyFallback: const ['Nunito'],
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              color: p.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.displaySmall?.copyWith(
                                  color: p.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                displayHandle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: p.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // 2x2 Interactive Stat Grid
                    Column(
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
                                  onTap: () =>
                                      Navigator.pushNamed(context, '/streak'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _StatCard(
                                  icon: Icons.bolt_rounded,
                                  iconColor: p.bee,
                                  value: '${appState.xp}',
                                  label: 'Total XP',
                                  onTap: () => Navigator.pushNamed(
                                    context,
                                    '/leaderboard',
                                  ),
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
                                  onTap: () =>
                                      Navigator.pushNamed(context, '/kamus'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _StatCard(
                                  icon: Icons.emoji_events_rounded,
                                  iconColor: p.beetle,
                                  value: appState.leagueName,
                                  label: 'Liga',
                                  onTap: () => Navigator.pushNamed(
                                    context,
                                    '/leaderboard',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Clean Navigation Rows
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
                      label: 'FeelSound',
                      onTap: () => Navigator.pushNamed(context, '/feelsound'),
                    ),
                    const SizedBox(height: 20),

                    if (appState.isGuest) ...[
                      IsyaraTactileButton(
                        label: 'Daftar untuk Masuk Leaderboard',
                        icon: Icons.cloud_upload_rounded,
                        backgroundColor: p.secondary,
                        shadowColor: p.secondaryShadow,
                        textColor: p.onSecondary,
                        fullWidth: true,
                        onPressed: () => Navigator.pushNamed(
                          context,
                          '/auth',
                          arguments: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    IsyaraTactileButton(
                      label: appState.isGuest ? 'Ganti Akun' : 'Keluar',
                      icon: Icons.logout_rounded,
                      backgroundColor: p.errorContainer,
                      shadowColor: p.errorShadow,
                      textColor: p.onErrorContainer,
                      borderColor: p.error,
                      fullWidth: true,
                      onPressed: () => _logout(context),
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
  final VoidCallback onTap;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return IsyaraCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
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
                  style: textTheme.headlineSmall?.copyWith(color: p.onSurface),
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
                  style: textTheme.titleMedium?.copyWith(color: p.onSurface),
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
