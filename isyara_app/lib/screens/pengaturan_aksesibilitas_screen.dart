import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/feelsound_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class PengaturanAksesibilitasScreen extends StatelessWidget {
  const PengaturanAksesibilitasScreen({super.key});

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
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Task Flow Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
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
                      'Aksesibilitas',
                      style: textTheme.headlineSmall?.copyWith(
                        color: p.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Main Accessibility Toggles
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Group 1: Tampilan
                    _SectionHeading(title: 'Tampilan'),
                    const SizedBox(height: 8),
                    Semantics(
                      container: true,
                      label: 'Tampilan',
                      child: IsyaraCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            _SwitchSettingRow(
                              icon: Icons.contrast_rounded,
                              iconColor: p.secondary,
                              title: 'Kontras Tinggi',
                              subtitle:
                                  'Latar gelap berbatas tajam untuk visibilitas maksimal',
                              value: settings.highContrast,
                              semanticLabel: 'Mode Kontras Tinggi',
                              onChanged: (val) {
                                appState.updateSettings(
                                  settings.copyWith(highContrast: val),
                                );
                              },
                            ),
                            Divider(
                              height: 2,
                              thickness: 2,
                              color: p.outline,
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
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
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      _TextScalePill(
                                        label: '100%',
                                        selected:
                                            (settings.textScale - 1.0).abs() <
                                                0.05,
                                        onTap: () => appState.updateSettings(
                                          settings.copyWith(textScale: 1.0),
                                        ),
                                      ),
                                      _TextScalePill(
                                        label: '125%',
                                        selected:
                                            (settings.textScale - 1.25).abs() <
                                                0.05,
                                        onTap: () => appState.updateSettings(
                                          settings.copyWith(textScale: 1.25),
                                        ),
                                      ),
                                      _TextScalePill(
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
                    ),

                    const SizedBox(height: 20),

                    // Group 2: Kamera & Sensorik
                    _SectionHeading(title: 'Kamera & Sensorik'),
                    const SizedBox(height: 8),
                    Semantics(
                      container: true,
                      label: 'Kamera dan Sensorik',
                      child: IsyaraCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            _SwitchSettingRow(
                              icon: Icons.slow_motion_video_rounded,
                              iconColor: p.primary,
                              title: 'Adaptive Pace',
                              subtitle:
                                  'Jendela deteksi 45 frame untuk variasi kecepatan motorik',
                              value: settings.adaptivePace,
                              semanticLabel: 'Adaptive Pace',
                              onChanged: (val) {
                                appState.updateSettings(
                                  settings.copyWith(adaptivePace: val),
                                );
                              },
                            ),
                            Divider(
                              height: 2,
                              thickness: 2,
                              color: p.outline,
                            ),
                            _SwitchSettingRow(
                              icon: Icons.vibration_rounded,
                              iconColor: p.streak,
                              title: 'Getaran Haptic',
                              subtitle:
                                  'Umpan balik sentuhan untuk latihan dan radar FeelSound',
                              value: settings.hapticEnabled,
                              semanticLabel: 'Getaran Haptic',
                              onChanged: (val) {
                                appState.updateSettings(
                                  settings.copyWith(hapticEnabled: val),
                                );
                                feelSound.setHapticEnabled(val);
                              },
                            ),
                            Divider(
                              height: 2,
                              thickness: 2,
                              color: p.outline,
                            ),
                            _SwitchSettingRow(
                              icon: Icons.accessibility_rounded,
                              iconColor: p.beetle,
                              title: 'Skeleton Tangan',
                              subtitle:
                                  'Tampilkan overlay titik sendi tangan saat kamera aktif',
                              value: settings.skeletonOverlay,
                              semanticLabel: 'Skeleton Tangan',
                              onChanged: (val) {
                                appState.updateSettings(
                                  settings.copyWith(skeletonOverlay: val),
                                );
                              },
                            ),
                            Divider(
                              height: 2,
                              thickness: 2,
                              color: p.outline,
                            ),
                            _SwitchSettingRow(
                              icon: Icons.graphic_eq_rounded,
                              iconColor: p.secondary,
                              title: 'Conductive EQ (1–3 kHz)',
                              subtitle:
                                  'Penguatan pita vokal 1–3 kHz secara real-time di perangkat',
                              value: settings.conductiveEqEnabled,
                              semanticLabel: 'Conductive EQ 1 sampai 3 kHz',
                              onChanged: (val) {
                                appState.updateSettings(
                                  settings.copyWith(conductiveEqEnabled: val),
                                );
                                feelSound.setConductiveEq(val);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Group 3: Privasi & Batasan Non-Medis
                    _SectionHeading(title: 'Privasi & Batasan Non-Medis'),
                    const SizedBox(height: 8),
                    IsyaraCard(
                      backgroundColor: p.surfaceContainer,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                color: p.primary,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Zero-Raw-Data Privacy',
                                      style: textTheme.labelLarge?.copyWith(
                                        color: p.onSurface,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Seluruh kamera & audio diproses di RAM perangkat. Tidak ada video wajah atau rekaman suara yang disimpan.',
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: p.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Divider(
                              height: 2,
                              thickness: 2,
                              color: p.outline,
                            ),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: p.secondary,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Batasan Non-Medis',
                                      style: textTheme.labelLarge?.copyWith(
                                        color: p.onSurface,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Conductive EQ dan FeelSound adalah alat bantu non-medis, bukan pengganti alat bantu dengar klinis atau diagnosis audiolog.',
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: p.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),

            // Save CTA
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

class _SectionHeading extends StatelessWidget {
  final String title;

  const _SectionHeading({required this.title});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: p.onSurfaceVariant,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w800,
          ),
    );
  }
}

class _SwitchSettingRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final bool value;
  final String semanticLabel;
  final ValueChanged<bool> onChanged;

  const _SwitchSettingRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.value,
    required this.semanticLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      toggled: value,
      label: semanticLabel,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        color: p.onSurface,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: textTheme.bodyMedium?.copyWith(
                          color: p.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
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

class _TextScalePill extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TextScalePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_TextScalePill> createState() => _TextScalePillState();
}

class _TextScalePillState extends State<_TextScalePill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final bg = widget.selected ? p.secondary : p.surface;
    final fg = widget.selected ? p.onSecondary : p.onSurface;
    final border = widget.selected ? p.secondaryShadow : p.outline;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: 'Ukuran teks ${widget.label}',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration:
              reducedMotion ? Duration.zero : const Duration(milliseconds: 80),
          transform: Matrix4.translationValues(0, _pressed ? 3 : 0, 0),
          constraints: const BoxConstraints(minHeight: 48, minWidth: 72),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: 2),
            boxShadow: _pressed
                ? const []
                : [
                    BoxShadow(
                      color: border,
                      offset: const Offset(0, 4),
                      blurRadius: 0,
                    ),
                  ],
          ),
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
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
