import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/feelsound_models.dart';
import '../services/feelsound_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class FeelSoundMusikTaktilScreen extends StatefulWidget {
  const FeelSoundMusikTaktilScreen({super.key});

  @override
  State<FeelSoundMusikTaktilScreen> createState() =>
      _FeelSoundMusikTaktilScreenState();
}

class _FeelSoundMusikTaktilScreenState
    extends State<FeelSoundMusikTaktilScreen> {
  static const List<String> _beatStyles = ['Pop', 'Lo-Fi', 'Klasik'];

  late String _selectedBeatStyle;

  @override
  void initState() {
    super.initState();
    final feelSound = context.read<FeelSoundService>();
    final appState = context.read<AppState>();
    _selectedBeatStyle = feelSound.beatStyle;
    feelSound.setHapticEnabled(appState.settings.hapticEnabled);
    if (feelSound.isConductiveEqEnabled !=
        appState.settings.conductiveEqEnabled) {
      feelSound.setConductiveEq(appState.settings.conductiveEqEnabled);
    }
  }

  void _selectBeatStyle(String style) {
    final feelSound = context.read<FeelSoundService>();
    feelSound.setBeatStyle(style);
    setState(() {
      _selectedBeatStyle = style;
    });
  }

  Future<void> _toggleConductiveEq(bool enabled) async {
    final feelSound = context.read<FeelSoundService>();
    final appState = context.read<AppState>();
    await feelSound.setConductiveEq(enabled);
    await appState.updateSettings(
      appState.settings.copyWith(conductiveEqEnabled: enabled),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final feelSound = context.read<FeelSoundService>();
    feelSound.setHapticEnabled(appState.settings.hapticEnabled);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header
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
                    'FeelSound',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(color: p.onSurface),
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildModeSwitcher(p),
                    const SizedBox(height: 16),
                    _buildEqualizerCard(p, feelSound),
                    const SizedBox(height: 16),
                    _buildBeatStyleSelector(p),
                    const SizedBox(height: 16),
                    _buildConductiveEqRow(
                      p,
                      appState.settings.conductiveEqEnabled,
                    ),
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: IsyaraTactileButton(
                label: 'Rasakan Getaran',
                icon: Icons.vibration_rounded,
                backgroundColor: p.primary,
                shadowColor: p.primaryShadow,
                textColor: p.onPrimary,
                fullWidth: true,
                onPressed: () => feelSound.triggerMusicTestPulse(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSwitcher(IsyaraPalette p) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              selected: false,
              label: 'Pindah ke Radar Suara',
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pushReplacementNamed(
                  context,
                  '/feelsound',
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: Text(
                    'RADAR SUARA',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: true,
              label: 'Musik Taktil aktif',
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  color: p.secondary,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: p.secondaryShadow,
                      offset: const Offset(0, 3),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Text(
                  'MUSIK TAKTIL',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: p.onSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEqualizerCard(
    IsyaraPalette p,
    FeelSoundService feelSound,
  ) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final barColors = [
      p.primaryBright,
      p.secondary,
      p.streak,
      p.beetle,
      p.primaryBright,
      p.secondary,
      p.bee,
    ];

    return IsyaraCard(
      padding: const EdgeInsets.all(20),
      child: StreamBuilder<MusicSpectrumFrame>(
        stream: feelSound.musicStream,
        initialData: MusicSpectrumFrame.idle,
        builder: (context, snapshot) {
          final frame = snapshot.data ?? MusicSpectrumFrame.idle;
          final energies = frame.bandEnergies.length >= 7
              ? frame.bandEnergies
              : MusicSpectrumFrame.idle.bandEnergies;

          return Column(
            children: [
              Text(
                'SUB-BASS 20–250 HZ',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: p.beetle,
                ),
              ),
              const SizedBox(height: 20),
              ExcludeSemantics(
                child: SizedBox(
                  height: 128,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(7, (i) {
                      final energy = energies[i].clamp(0.1, 1.0);
                      final barHeight = 20.0 + energy * 104.0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: AnimatedContainer(
                          duration: reducedMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 120),
                          curve: Curves.easeOut,
                          width: 16,
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: barColors[i],
                            borderRadius: BorderRadius.circular(999),
                            border: p.isHighContrast
                                ? Border.all(color: p.outline, width: 1.5)
                                : null,
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Ritme Bass Aktif',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: p.onSurface,
                    ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBeatStyleSelector(IsyaraPalette p) {
    return Row(
      children: List.generate(_beatStyles.length, (i) {
        final style = _beatStyles[i];
        final selected = _selectedBeatStyle == style;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < _beatStyles.length - 1 ? 8 : 0),
            child: Semantics(
              button: true,
              selected: selected,
              label: style,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _selectBeatStyle(style),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? p.secondary : p.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected ? p.secondaryShadow : p.outline,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: selected ? p.secondaryShadow : p.outline,
                        offset: const Offset(0, 4),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: Text(
                    style,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: selected ? p.onSecondary : p.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildConductiveEqRow(IsyaraPalette p, bool enabled) {
    return IsyaraCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: MergeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(Icons.headphones_rounded, size: 24, color: p.secondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Conductive EQ (1–3 kHz)',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: p.onSurface,
                      ),
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: enabled,
                activeThumbColor: p.onPrimary,
                activeTrackColor: p.primaryBright,
                onChanged: _toggleConductiveEq,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
