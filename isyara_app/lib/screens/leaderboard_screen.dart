import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/firebase_sync_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

enum _LeaderboardScope { global, signSystem, cohort }

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  _LeaderboardScope _scope = _LeaderboardScope.global;

  List<_LeaderboardEntry> _mergeCloudOrFallbackEntries(
    AppState appState,
    List<CloudLeaderboardMember> cloudMembers,
  ) {
    final currentUsername = appState.currentUser?.username ?? '';
    final userName = appState.currentUser?.name.trim().isNotEmpty == true
        ? appState.currentUser!.name
        : 'Kamu';

    if (cloudMembers.isNotEmpty) {
      final list = <_LeaderboardEntry>[];
      var foundCurrentUser = false;
      for (final member in cloudMembers) {
        final isMe =
            currentUsername.isNotEmpty && member.username == currentUsername;
        if (isMe) foundCurrentUser = true;
        list.add(
          _LeaderboardEntry(
            name: member.name,
            initials: _initialsFrom(member.name),
            xp: isMe && appState.xp > member.xp ? appState.xp : member.xp,
            isCurrentUser: isMe,
          ),
        );
      }
      if (!foundCurrentUser && currentUsername.isNotEmpty) {
        list.add(
          _LeaderboardEntry(
            name: userName,
            initials: appState.currentUser?.initials ?? 'K',
            xp: appState.xp,
            isCurrentUser: true,
          ),
        );
      }
      list.sort((a, b) => b.xp.compareTo(a.xp));
      return list;
    }

    return _buildEntries(appState);
  }

  List<_LeaderboardEntry> _buildEntries(AppState appState) {
    final league = appState.leagueName;
    final activeSys = appState.settings.signSystemId;
    final peers = switch (league) {
      'Emas' => const [
          (name: 'Raka Pratama', xp: 1540, sys: 'bisindo'),
          (name: 'Sinta Dewi', xp: 1380, sys: 'bisindo'),
          (name: 'Maya Lin', xp: 1210, sys: 'asl'),
          (name: 'Aiman Hakim', xp: 1080, sys: 'bim'),
          (name: 'Farhan Hakim', xp: 940, sys: 'bisindo'),
          (name: 'Gita Lestari', xp: 880, sys: 'asl'),
        ],
      'Perak' => const [
          (name: 'Sinta Dewi', xp: 820, sys: 'bisindo'),
          (name: 'Aiman Hakim', xp: 710, sys: 'bim'),
          (name: 'Dina Larasati', xp: 615, sys: 'bisindo'),
          (name: 'Maya Lin', xp: 495, sys: 'asl'),
          (name: 'Nisa Rahma', xp: 420, sys: 'bim'),
          (name: 'Bagas Putra', xp: 340, sys: 'bisindo'),
        ],
      _ => const [
          (name: 'Dina Larasati', xp: 320, sys: 'bisindo'),
          (name: 'Bagas Putra', xp: 245, sys: 'bisindo'),
          (name: 'Maya Lin', xp: 180, sys: 'asl'),
          (name: 'Aiman Hakim', xp: 120, sys: 'bim'),
          (name: 'Raka Pratama', xp: 75, sys: 'bisindo'),
          (name: 'Nisa Rahma', xp: 30, sys: 'bim'),
        ],
    };

    final filteredPeers = _scope == _LeaderboardScope.signSystem
        ? peers.where((p) => p.sys == activeSys).toList()
        : (_scope == _LeaderboardScope.cohort ? const <({String name, int xp, String sys})>[] : peers);

    final userName = appState.currentUser?.name.trim().isNotEmpty == true
        ? appState.currentUser!.name
        : 'Kamu';

    final list = <_LeaderboardEntry>[
      for (final peer in filteredPeers)
        _LeaderboardEntry(
          name: peer.name,
          initials: _initialsFrom(peer.name),
          xp: peer.xp,
          isCurrentUser: false,
        ),
      _LeaderboardEntry(
        name: userName,
        initials: appState.currentUser?.initials ?? 'K',
        xp: appState.xp,
        isCurrentUser: true,
      ),
    ];

    list.sort((a, b) {
      final xpCmp = b.xp.compareTo(a.xp);
      if (xpCmp != 0) return xpCmp;
      if (a.isCurrentUser != b.isCurrentUser) {
        return a.isCurrentUser ? -1 : 1;
      }
      return a.name.compareTo(b.name);
    });

    return list;
  }

  static String _initialsFrom(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final textTheme = Theme.of(context).textTheme;
    final activeLeague = appState.leagueName;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final activeSys = appState.settings.signSystemId;

    final tiers = [
      (name: 'Perunggu', color: p.streak),
      (name: 'Perak', color: p.secondary),
      (name: 'Emas', color: p.bee),
    ];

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
                    semanticLabel: l10n?.backButtonLabel ?? 'Kembali',
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    l10n?.leaderboardTitle ?? 'Papan Peringkat',
                    style: textTheme.headlineSmall?.copyWith(color: p.onSurface),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n?.filterGlobalLabel ?? 'Global'),
                    selected: _scope == _LeaderboardScope.global,
                    onSelected: (_) =>
                        setState(() => _scope = _LeaderboardScope.global),
                  ),
                  ChoiceChip(
                    label: Text(
                      '${l10n?.filterSignSystemLabel ?? 'Sign System'} (${activeSys.toUpperCase()})',
                    ),
                    selected: _scope == _LeaderboardScope.signSystem,
                    onSelected: (_) =>
                        setState(() => _scope = _LeaderboardScope.signSystem),
                  ),
                  ChoiceChip(
                    label: Text(l10n?.filterCohortLabel ?? 'Cohort'),
                    selected: _scope == _LeaderboardScope.cohort,
                    onSelected: (_) =>
                        setState(() => _scope = _LeaderboardScope.cohort),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<CloudLeaderboardMember>>(
                stream: appState.watchCloudLeaderboard(
                  signSystemId:
                      _scope == _LeaderboardScope.signSystem ? activeSys : null,
                  cohortTag:
                      _scope == _LeaderboardScope.cohort ? activeSys : null,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Gagal memuat papan peringkat.',
                          style: textTheme.bodyLarge?.copyWith(color: p.error),
                        ),
                      ),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData &&
                      !appState.isGuest) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final entries = _mergeCloudOrFallbackEntries(
                    appState,
                    snapshot.data ?? const [],
                  );
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      // Minimalist League Tier Badges
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: tiers.map((tier) {
                          final active = tier.name == activeLeague;
                          final boxSize = active ? 68.0 : 50.0;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Container(
                              width: boxSize,
                              height: boxSize,
                              decoration: BoxDecoration(
                                color: active
                                    ? tier.color.withValues(alpha: 0.16)
                                    : p.surfaceContainer,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: active ? tier.color : p.outline,
                                  width: active ? 3 : 2,
                                ),
                              ),
                              child: Icon(
                                Icons.emoji_events_rounded,
                                size: active ? 36 : 24,
                                color: active ? tier.color : p.disabled,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Liga $activeLeague',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineSmall
                            ?.copyWith(color: p.onSurface),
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
                        const SizedBox(height: 16),
                      ],

                      // Ranked Standings List
                      IsyaraCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < entries.length; i++) ...[
                              _LeaderboardRow(
                                rank: i + 1,
                                entry: entries[i],
                                isFirst: i == 0,
                                isLast: i == entries.length - 1,
                              ),
                              if (i == 2 && entries.length > 3)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.surfaceContainer,
                                    border: Border.symmetric(
                                      horizontal: BorderSide(
                                        color: p.primaryBright,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.arrow_upward_rounded,
                                        size: 16,
                                        color: p.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'ZONA PROMOSI',
                                        style: TextStyle(
                                          fontFamily: 'Nunito',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.8,
                                          color: p.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else if (i < entries.length - 1)
                                Divider(
                                    height: 2, thickness: 2, color: p.outline),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaderboardEntry {
  final String name;
  final String initials;
  final int xp;
  final bool isCurrentUser;

  const _LeaderboardEntry({
    required this.name,
    required this.initials,
    required this.xp,
    required this.isCurrentUser,
  });
}

class _LeaderboardRow extends StatelessWidget {
  final int rank;
  final _LeaderboardEntry entry;
  final bool isFirst;
  final bool isLast;

  const _LeaderboardRow({
    required this.rank,
    required this.entry,
    required this.isFirst,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bgColor = entry.isCurrentUser ? p.primaryContainer : Colors.transparent;
    final nameColor =
        entry.isCurrentUser ? p.onPrimaryContainer : p.onSurface;

    Widget rankWidget;
    if (rank <= 3) {
      final medalColor = switch (rank) {
        1 => p.bee,
        2 => p.onSurfaceVariant,
        _ => p.streak,
      };
      rankWidget = Icon(
        Icons.workspace_premium_rounded,
        color: medalColor,
        size: 26,
      );
    } else {
      rankWidget = Text(
        '$rank',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 15,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: p.onSurfaceVariant,
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.vertical(
          top: isFirst ? const Radius.circular(18) : Radius.zero,
          bottom: isLast ? const Radius.circular(18) : Radius.zero,
        ),
      ),
      child: Row(
        children: [
          SizedBox(width: 32, child: Center(child: rankWidget)),
          const SizedBox(width: 10),
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: entry.isCurrentUser ? p.primary : p.surfaceContainer,
              shape: BoxShape.circle,
              border: Border.all(
                color: entry.isCurrentUser ? p.primaryShadow : p.outline,
                width: 2,
              ),
            ),
            child: Text(
              entry.initials,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: entry.isCurrentUser ? p.onPrimary : p.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: nameColor,
                    fontSize: 16,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${entry.xp} XP',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: nameColor,
            ),
          ),
        ],
      ),
    );
  }
}
