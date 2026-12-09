import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models/feelsound_models.dart';
import '../services/feelsound_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class FeelSoundRadarScreen extends StatefulWidget {
  const FeelSoundRadarScreen({super.key});

  @override
  State<FeelSoundRadarScreen> createState() => _FeelSoundRadarScreenState();
}

class _FeelSoundRadarScreenState extends State<FeelSoundRadarScreen>
    with SingleTickerProviderStateMixin {
  StreamSubscription<FeelSoundEvent>? _eventSub;
  FeelSoundEvent? _latestEvent;
  bool _isListening = false;
  bool _isFlashing = false;

  late AnimationController _flashController;
  Timer? _flashStopTimer;

  @override
  void initState() {
    super.initState();
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );

    final feelSound = context.read<FeelSoundService>();
    final appState = context.read<AppState>();
    feelSound.setHapticEnabled(appState.settings.hapticEnabled);
    _isListening = feelSound.isListening;

    _eventSub = feelSound.eventStream.listen((event) {
      if (!mounted) return;
      setState(() {
        _latestEvent = event;
      });
      if (event.shouldFlashScreen) {
        _triggerScreenFlash();
      } else {
        _stopScreenFlash();
      }
    });
  }

  void _triggerScreenFlash() {
    _flashStopTimer?.cancel();
    final reducedMotion =
        mounted ? MediaQuery.disableAnimationsOf(context) : false;

    setState(() => _isFlashing = true);
    if (!reducedMotion) {
      _flashController.repeat(reverse: true);
    }

    _flashStopTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      _stopScreenFlash();
    });
  }

  void _stopScreenFlash() {
    _flashStopTimer?.cancel();
    _flashController.stop();
    if (mounted && _isFlashing) {
      setState(() => _isFlashing = false);
    }
  }

  Future<void> _toggleYamnetRadar() async {
    final feelSound = context.read<FeelSoundService>();
    if (_isListening) {
      await feelSound.stopListening();
      if (!mounted) return;
      setState(() => _isListening = false);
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

    await feelSound.startListening();
    if (!mounted) return;
    setState(() => _isListening = feelSound.isListening);
  }

  @override
  void dispose() {
    _flashStopTimer?.cancel();
    _flashController.dispose();
    _eventSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final feelSound = context.read<FeelSoundService>();
    feelSound.setHapticEnabled(appState.settings.hapticEnabled);

    return Scaffold(
      backgroundColor: p.surface,
      body: Stack(
        children: [
          SafeArea(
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
                        _buildActiveAlertBanner(p),
                        const SizedBox(height: 16),
                        _buildRadarListCard(p, feelSound),
                        const SizedBox(height: 16),
                        IsyaraTactileButton(
                          label: 'Pergi ke demo',
                          icon: Icons.science_rounded,
                          backgroundColor: p.surface,
                          borderColor: p.secondary,
                          shadowColor: p.secondaryShadow,
                          textColor: p.secondary,
                          fullWidth: true,
                          onPressed: () => Navigator.pushNamed(
                            context,
                            '/feelsound-demo',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: IsyaraTactileButton(
                    label: _isListening ? 'Hentikan Radar' : 'Mulai Radar',
                    icon: _isListening
                        ? Icons.mic_off_rounded
                        : Icons.graphic_eq_rounded,
                    backgroundColor: _isListening ? p.error : p.primary,
                    shadowColor:
                        _isListening ? p.errorShadow : p.primaryShadow,
                    textColor: _isListening ? p.onError : p.onPrimary,
                    fullWidth: true,
                    onPressed: _toggleYamnetRadar,
                  ),
                ),
              ],
            ),
          ),
          if (_isFlashing) _buildScreenFlashOverlay(p),
        ],
      ),
    );
  }

  Widget _buildScreenFlashOverlay(IsyaraPalette p) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _flashController,
        builder: (context, _) {
          final opacity =
              reducedMotion ? 0.85 : (0.35 + 0.65 * _flashController.value);
          return Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: p.error.withValues(alpha: opacity),
                width: 8,
              ),
              color: p.errorContainer.withValues(alpha: opacity * 0.16),
            ),
          );
        },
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
              selected: true,
              label: 'Radar Suara aktif',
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
                  'RADAR SUARA',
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
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: false,
              label: 'Pindah ke Musik Taktil',
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pushReplacementNamed(
                  context,
                  '/musik-taktil',
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: Text(
                    'SUARA TAKTIL',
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
        ],
      ),
    );
  }

  Widget _buildActiveAlertBanner(IsyaraPalette p) {
    final event = _latestEvent;
    final bool isDanger = event != null && event.shouldFlashScreen;

    final Color bg = event == null
        ? p.surfaceContainer
        : (isDanger ? p.errorContainer : p.primaryContainer);
    final Color border = event == null
        ? p.outline
        : (isDanger ? p.error : p.primaryBright);
    final Color fg = event == null
        ? p.onSurface
        : (isDanger ? p.onErrorContainer : p.onPrimaryContainer);

    final String title =
        event?.title ?? (_isListening ? 'Mendengarkan' : 'Radar Siaga');

    return Semantics(
      liveRegion: true,
      label: title,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border, width: 2),
          boxShadow: [
            BoxShadow(
              color: border,
              offset: const Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              event == null
                  ? Icons.radar_rounded
                  : Icons.notifications_active_rounded,
              size: 32,
              color: fg,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: fg,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadarListCard(
    IsyaraPalette p,
    FeelSoundService feelSound,
  ) {
    final rows = [
      (
        category: SoundAlertCategory.sirenAlarm,
        label: 'Sirine & Alarm',
        icon: Icons.campaign_rounded,
        color: p.error,
      ),
      (
        category: SoundAlertCategory.vehicleHorn,
        label: 'Klakson Jalan',
        icon: Icons.directions_car_rounded,
        color: p.streak,
      ),
      (
        category: SoundAlertCategory.doorbellKnock,
        label: 'Bel Pintu',
        icon: Icons.doorbell_rounded,
        color: p.secondary,
      ),
      (
        category: SoundAlertCategory.voiceCall,
        label: 'Panggilan Suara',
        icon: Icons.record_voice_over_rounded,
        color: p.beetle,
      ),
    ];

    return IsyaraCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: List.generate(rows.length, (i) {
          final row = rows[i];
          final isEnabled = feelSound.isCategoryEnabled(row.category);
          final isDetected = isEnabled && _latestEvent?.category == row.category;
          final String statusText = isDetected
              ? 'Terdeteksi'
              : (isEnabled ? 'Siaga' : 'Mati');
          final Color statusColor = isDetected
              ? p.error
              : (isEnabled ? p.primary : p.onSurfaceVariant);

          return Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(row.icon, size: 24, color: row.color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              row.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(color: p.onSurface),
                            ),
                            Text(
                              statusText,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: isEnabled,
                        activeThumbColor: p.onPrimary,
                        activeTrackColor: p.primaryBright,
                        onChanged: (enabled) {
                          setState(() {
                            feelSound.setCategoryEnabled(row.category, enabled);
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              if (i < rows.length - 1)
                Divider(height: 2, thickness: 2, color: p.outline),
            ],
          );
        }),
      ),
    );
  }
}
