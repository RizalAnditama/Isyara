import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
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
  static const List<String> _focusModes = [
    'Semua Suara',
    'Bass & Ketukan',
    'Suara & Vokal',
  ];

  late FeelSoundService _feelSound;
  late String _selectedFocusMode;
  late double _sensitivity;
  bool _isListening = false;
  bool _ambientActive = false;
  bool _startedByThisScreen = false;

  @override
  void initState() {
    super.initState();
    _feelSound = context.read<FeelSoundService>();
    final appState = context.read<AppState>();
    _selectedFocusMode = _feelSound.tactileFocusMode;
    _sensitivity = _feelSound.tactileSensitivity;
    _isListening = _feelSound.isListening;
    _ambientActive = _feelSound.isAmbientTactileMode;
    _feelSound.setHapticEnabled(appState.settings.hapticEnabled);
    if (_feelSound.isConductiveEqEnabled !=
        appState.settings.conductiveEqEnabled) {
      _feelSound.setConductiveEq(appState.settings.conductiveEqEnabled);
    }
  }

  void _selectFocusMode(String mode) {
    _feelSound.setTactileFocusMode(mode);
    setState(() {
      _selectedFocusMode = mode;
    });
  }

  void _updateSensitivity(double value) {
    _feelSound.setTactileSensitivity(value);
    setState(() {
      _sensitivity = value;
    });
  }

  Future<void> _toggleConductiveEq(bool enabled) async {
    final appState = context.read<AppState>();
    await _feelSound.setConductiveEq(enabled);
    await appState.updateSettings(
      appState.settings.copyWith(conductiveEqEnabled: enabled),
    );
  }

  Future<void> _toggleAmbientTactile() async {
    if (_isListening && _ambientActive) {
      _feelSound.setAmbientTactileMode(false);
      await _feelSound.stopListening();
      _startedByThisScreen = false;
      if (!mounted) return;
      setState(() {
        _ambientActive = false;
        _isListening = false;
      });
      return;
    }

    var granted = true;
    try {
      final status = await Permission.microphone.request();
      granted = status.isGranted;
    } catch (_) {
      granted = true;
    }
    if (!granted) return;

    _feelSound.setAmbientTactileMode(true);
    _startedByThisScreen = !_feelSound.isListening;
    await _feelSound.startListening();
    if (!mounted) return;
    setState(() {
      _ambientActive = _feelSound.isAmbientTactileMode;
      _isListening = _feelSound.isListening;
    });
  }

  @override
  void dispose() {
    if (_ambientActive) {
      _feelSound.setAmbientTactileMode(false);
    }
    if (_startedByThisScreen && _feelSound.isListening) {
      unawaited(_feelSound.stopListening());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    _feelSound.setHapticEnabled(appState.settings.hapticEnabled);
    final isRunning = _isListening && _ambientActive;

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
                    _buildEqualizerCard(p, isRunning),
                    const SizedBox(height: 16),
                    _buildFocusModeSelector(p),
                    const SizedBox(height: 16),
                    _buildSensitivityCard(p),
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
                label: isRunning ? 'Hentikan Suara Taktil' : 'Mulai Suara Taktil',
                icon: isRunning ? Icons.vibration_rounded : Icons.mic_rounded,
                backgroundColor: isRunning ? p.error : p.primary,
                shadowColor: isRunning ? p.errorShadow : p.primaryShadow,
                textColor: isRunning ? p.onError : p.onPrimary,
                fullWidth: true,
                onPressed: _toggleAmbientTactile,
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
              label: 'Suara Taktil aktif',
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
                  'SUARA TAKTIL',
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

  Widget _buildEqualizerCard(IsyaraPalette p, bool isRunning) {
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
        stream: _feelSound.musicStream,
        initialData: MusicSpectrumFrame.idle,
        builder: (context, snapshot) {
          final frame = snapshot.data ?? MusicSpectrumFrame.idle;
          final energies = frame.bandEnergies.length >= 7
              ? frame.bandEnergies
              : MusicSpectrumFrame.idle.bandEnergies;
          final intensityPct = (frame.subBassEnergy * 100).round().clamp(0, 100);

          return Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'SPEKTRUM SUARA SEKITAR',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: p.beetle,
                      ),
                    ),
                  ),
                  Text(
                    'Intensitas $intensityPct%',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: isRunning ? p.primary : p.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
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
                isRunning
                    ? 'Aktif • Mengubah suara sekitar ke getaran'
                    : 'Siaga • Ketuk Mulai untuk dengar sekitar',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: p.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFocusModeSelector(IsyaraPalette p) {
    return Row(
      children: List.generate(_focusModes.length, (i) {
        final mode = _focusModes[i];
        final selected = _selectedFocusMode == mode;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < _focusModes.length - 1 ? 8 : 0),
            child: Semantics(
              button: true,
              selected: selected,
              label: mode,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _selectFocusMode(mode),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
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
                    mode,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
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

  Widget _buildSensitivityCard(IsyaraPalette p) {
    return IsyaraCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sensitivitas Getaran',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: p.onSurface,
                    ),
              ),
              Text(
                '${(_sensitivity * 100).round()}%',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: p.secondary,
                ),
              ),
            ],
          ),
          Slider(
            value: _sensitivity,
            min: 0.2,
            max: 1.0,
            divisions: 8,
            activeColor: p.primaryBright,
            onChanged: _updateSensitivity,
          ),
        ],
      ),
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
