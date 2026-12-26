import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/sign_system_pack.dart';
import '../services/feelsound_service.dart';
import '../services/sign_pack_manager.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class PengaturanAksesibilitasScreen extends StatelessWidget {
  const PengaturanAksesibilitasScreen({super.key});

  static const List<({String label, String locale, String signSystem})>
      _countryPresets = [
    (label: 'Indonesia (BISINDO)', locale: 'id-ID', signSystem: 'bisindo'),
    (label: 'USA / Intl (ASL)', locale: 'en-US', signSystem: 'asl'),
    (label: 'Malaysia (BIM)', locale: 'ms-MY', signSystem: 'bim'),
  ];

  static const List<({String code, String label})> _localeChoices = [
    (code: 'id-ID', label: 'ID'),
    (code: 'en-US', label: 'EN'),
    (code: 'ms-MY', label: 'MS'),
    (code: 'fil-PH', label: 'FIL'),
    (code: 'th-TH', label: 'TH'),
    (code: 'vi-VN', label: 'VI'),
    (code: 'km-KH', label: 'KM'),
    (code: 'my-MM', label: 'MY'),
  ];

  static const List<({String id, String label})> _defaultSignSystems = [
    (id: 'bisindo', label: 'BISINDO'),
    (id: 'asl', label: 'ASL'),
    (id: 'bim', label: 'BIM'),
  ];

  SignPackManager? _watchPackManagerOrNull(BuildContext context) {
    try {
      return Provider.of<SignPackManager>(context, listen: true);
    } catch (_) {
      return null;
    }
  }

  void _navigateBackOrHome(BuildContext context) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, '/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final settings = appState.settings;
    final feelSound = context.read<FeelSoundService>();
    final packManager = _watchPackManagerOrNull(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final textTheme = Theme.of(context).textTheme;

    final dynamicSystems = <({String id, String label})>[
      ..._defaultSignSystems,
      if (packManager != null)
        for (final entry in packManager.installedPacks.values)
          if (!_defaultSignSystems.any((s) => s.id == entry.manifest.signSystemId))
            (
              id: entry.manifest.signSystemId,
              label: entry.manifest.signSystemId.toUpperCase(),
            ),
    ];
    final InstalledSignPack? activePack =
        packManager?.getPack(settings.signSystemId);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Task Flow Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Kembali',
                    onPressed: () => _navigateBackOrHome(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n?.accessibilitySettingsTitle ?? 'Aksesibilitas & Bahasa',
                      style: textTheme.headlineSmall?.copyWith(
                        color: p.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Clean Stitch Toggles
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Country Presets & Independent App Locale + Sign System
                    IsyaraCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n?.quickCountryPresetsTitle ??
                                'Preset Cepat Negara',
                            style: textTheme.titleMedium?.copyWith(
                              color: p.onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final preset in _countryPresets)
                                _TextScaleButton(
                                  label: preset.label,
                                  selected: settings.appLocaleCode ==
                                          preset.locale &&
                                      settings.signSystemId ==
                                          preset.signSystem,
                                  onTap: () => appState.updateSettings(
                                    settings.copyWith(
                                      appLocaleCode: preset.locale,
                                      signSystemId: preset.signSystem,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          const SizedBox(height: 14),
                          Text(
                            l10n?.appLocaleLabel ?? 'Bahasa Aplikasi (UI & Suara)',
                            style: textTheme.titleMedium?.copyWith(
                              color: p.onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final loc in _localeChoices)
                                _TextScaleButton(
                                  label: loc.label,
                                  selected:
                                      settings.appLocaleCode == loc.code,
                                  onTap: () => appState.updateSettings(
                                    settings.copyWith(appLocaleCode: loc.code),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          const SizedBox(height: 14),
                          Text(
                            l10n?.signSystemLabel ?? 'Sistem Isyarat',
                            style: textTheme.titleMedium?.copyWith(
                              color: p.onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final sys in dynamicSystems)
                                _TextScaleButton(
                                  label: sys.label,
                                  selected: settings.signSystemId == sys.id,
                                  onTap: () => appState.updateSettings(
                                    settings.copyWith(signSystemId: sys.id),
                                  ),
                                ),
                            ],
                          ),
                          if (activePack != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: p.surfaceContainer,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: p.outline, width: 1.5),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${activePack.manifest.displayName} (${activePack.manifest.license})',
                                    style: textTheme.labelLarge?.copyWith(
                                      color: p.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${activePack.manifest.attribution.organization} • ${activePack.manifest.attribution.validationStatus}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      fontSize: 13,
                                      color: p.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          IsyaraTactileButton(
                            label: 'Katalog Paket ASEAN',
                            icon: Icons.download_for_offline_rounded,
                            backgroundColor: p.secondary,
                            shadowColor: p.secondaryShadow,
                            textColor: p.onSecondary,
                            fullWidth: true,
                            onPressed: () => Navigator.pushNamed(
                              context,
                              '/pack-catalog',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    IsyaraCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.brightness_6_rounded,
                                      color: p.secondary,
                                      size: 24,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        l10n?.themeModeTitle ?? 'Tema Tampilan',
                                        style: textTheme.titleMedium?.copyWith(
                                          color: p.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final mode in const [
                                      (id: 'system', label: 'Otomatis'),
                                      (id: 'light', label: 'Terang'),
                                      (id: 'dark', label: 'Gelap'),
                                    ])
                                      _TextScaleButton(
                                        label: mode.label,
                                        selected: settings.themeMode == mode.id,
                                        onTap: () => appState.updateSettings(
                                          settings.copyWith(themeMode: mode.id),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          _SwitchSettingRow(
                            icon: Icons.contrast_rounded,
                            iconColor: p.secondary,
                            title: 'Kontras Tinggi',
                            value: settings.highContrast,
                            onChanged: (val) {
                              appState.updateSettings(
                                settings.copyWith(highContrast: val),
                              );
                            },
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.format_size_rounded,
                                  color: p.secondary,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Ukuran Teks',
                                    style: textTheme.titleMedium?.copyWith(
                                      color: p.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    _TextScaleButton(
                                      label: '100%',
                                      selected:
                                          (settings.textScale - 1.0).abs() <
                                              0.05,
                                      onTap: () => appState.updateSettings(
                                        settings.copyWith(textScale: 1.0),
                                      ),
                                    ),
                                    _TextScaleButton(
                                      label: '150%',
                                      selected:
                                          (settings.textScale - 1.5).abs() <
                                              0.05,
                                      onTap: () => appState.updateSettings(
                                        settings.copyWith(textScale: 1.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    IsyaraCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SwitchSettingRow(
                            icon: Icons.slow_motion_video_rounded,
                            iconColor: p.primary,
                            title: 'Adaptive Pace',
                            value: settings.adaptivePace,
                            onChanged: (val) {
                              appState.updateSettings(
                                settings.copyWith(adaptivePace: val),
                              );
                            },
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          _SwitchSettingRow(
                            icon: Icons.vibration_rounded,
                            iconColor: p.streak,
                            title: 'Getaran Haptic',
                            value: settings.hapticEnabled,
                            onChanged: (val) {
                              appState.updateSettings(
                                settings.copyWith(hapticEnabled: val),
                              );
                              feelSound.setHapticEnabled(val);
                            },
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          _SwitchSettingRow(
                            icon: Icons.bolt_rounded,
                            iconColor: p.streak,
                            title: l10n?.pocketBoostTitle ?? 'Pocket Boost Haptics',
                            value: settings.pocketBoostEnabled,
                            onChanged: (val) {
                              appState.updateSettings(
                                settings.copyWith(pocketBoostEnabled: val),
                              );
                              feelSound.setPocketBoostEnabled(val);
                            },
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          _SwitchSettingRow(
                            icon: Icons.accessibility_rounded,
                            iconColor: p.beetle,
                            title: 'Skeleton Tangan',
                            value: settings.skeletonOverlay,
                            onChanged: (val) {
                              appState.updateSettings(
                                settings.copyWith(skeletonOverlay: val),
                              );
                            },
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          _SwitchSettingRow(
                            icon: Icons.graphic_eq_rounded,
                            iconColor: p.secondary,
                            title: 'Conductive EQ',
                            value: settings.conductiveEqEnabled,
                            onChanged: (val) {
                              appState.updateSettings(
                                settings.copyWith(conductiveEqEnabled: val),
                              );
                              feelSound.setConductiveEq(val);
                            },
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          _AbTestingSettingSection(
                            demoVariant: settings.demoVariant,
                            abStats: appState.abStats,
                            onSelectVariant: (variant) => appState.updateSettings(
                              settings.copyWith(demoVariant: variant),
                            ),
                          ),
                          Divider(height: 2, thickness: 2, color: p.outline),
                          InkWell(
                            onTap: () => Navigator.pushNamed(
                              context,
                              '/camera-calibration',
                              arguments: true,
                            ),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 64),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.cameraswitch_rounded,
                                    color: p.primary,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Kalibrasi Tangan Kanan/Kiri',
                                      style: textTheme.titleMedium?.copyWith(
                                        color: p.onSurface,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: p.onSurfaceVariant,
                                  ),
                                ],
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

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: IsyaraTactileButton(
                label: 'Simpan Pengaturan',
                fullWidth: true,
                onPressed: () => _navigateBackOrHome(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchSettingRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchSettingRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      toggled: value,
      label: title,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(color: p.onSurface),
                ),
              ),
              const SizedBox(width: 12),
              Switch(
                value: value,
                onChanged: onChanged,
                activeThumbColor: p.surface,
                activeTrackColor: p.primaryBright,
                inactiveThumbColor: p.onSurfaceVariant,
                inactiveTrackColor: p.surfaceContainer,
                trackOutlineColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return p.primaryShadow;
                  }
                  return p.outline;
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextScaleButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TextScaleButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bg = selected ? p.secondary : p.surface;
    final fg = selected ? p.onSecondary : p.onSurface;
    final border = selected ? p.secondaryShadow : p.outline;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Ukuran teks $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: 2),
            boxShadow: [
              BoxShadow(
                color: border,
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
      ),
    );
  }
}

class _AbTestingSettingSection extends StatelessWidget {
  final String demoVariant;
  final Map<String, ({int trials, int totalDurationMs})> abStats;
  final ValueChanged<String> onSelectVariant;

  const _AbTestingSettingSection({
    required this.demoVariant,
    required this.abStats,
    required this.onSelectVariant,
  });

  String _formatStat(String key, String label) {
    final s = abStats[key];
    if (s == null || s.trials == 0) return '$label: Belum ada data';
    final avgSec = (s.totalDurationMs / s.trials / 1000).toStringAsFixed(1);
    return '$label: ${s.trials}x lulus • rata ${avgSec}d';
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.science_rounded, color: p.secondary, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'A/B Testing Peragaan',
                  style: textTheme.titleMedium?.copyWith(color: p.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          IsyaraAbDemoToggle(
            variant: demoVariant,
            onChanged: onSelectVariant,
          ),
          const SizedBox(height: 8),
          Text(
            '${_formatStat('avatar_3d', 'Avatar 3D')}  |  ${_formatStat('human_video', 'Video')}',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: p.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
