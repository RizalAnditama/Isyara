import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/feelsound_models.dart';
import '../services/feelsound_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class FeelSoundDemoScreen extends StatefulWidget {
  const FeelSoundDemoScreen({super.key});

  @override
  State<FeelSoundDemoScreen> createState() => _FeelSoundDemoScreenState();
}

class _FeelSoundDemoScreenState extends State<FeelSoundDemoScreen>
    with SingleTickerProviderStateMixin {
  StreamSubscription<FeelSoundEvent>? _eventSub;
  FeelSoundEvent? _latestEvent;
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

    _eventSub = feelSound.eventStream.listen((event) {
      if (!mounted) return;
      setState(() => _latestEvent = event);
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
    final feelSound = context.read<FeelSoundService>();
    final appState = context.watch<AppState>();
    feelSound.setHapticEnabled(appState.settings.hapticEnabled);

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

    return Scaffold(
      backgroundColor: p.surface,
      body: Stack(
        children: [
          SafeArea(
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
                        'Demo FeelSound',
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
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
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
                                    ? Icons.science_rounded
                                    : Icons.vibration_rounded,
                                size: 30,
                                color: fg,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  event?.title ?? 'Pilih Simulasi Getaran',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        color: fg,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        IsyaraCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              IsyaraTactileButton(
                                label: 'Uji Sirine & Alarm',
                                icon: Icons.campaign_rounded,
                                backgroundColor: p.error,
                                shadowColor: p.errorShadow,
                                textColor: p.onError,
                                fullWidth: true,
                                onPressed: () => feelSound.emitTestAlert(
                                  SoundAlertCategory.sirenAlarm,
                                ),
                              ),
                              const SizedBox(height: 12),
                              IsyaraTactileButton(
                                label: 'Uji Klakson Jalan',
                                icon: Icons.directions_car_rounded,
                                backgroundColor: p.streak,
                                shadowColor: p.outline,
                                textColor: p.onPrimary,
                                fullWidth: true,
                                onPressed: () => feelSound.emitTestAlert(
                                  SoundAlertCategory.vehicleHorn,
                                ),
                              ),
                              const SizedBox(height: 12),
                              IsyaraTactileButton(
                                label: 'Uji Bel Pintu',
                                icon: Icons.doorbell_rounded,
                                backgroundColor: p.secondary,
                                shadowColor: p.secondaryShadow,
                                textColor: p.onSecondary,
                                fullWidth: true,
                                onPressed: () => feelSound.emitTestAlert(
                                  SoundAlertCategory.doorbellKnock,
                                ),
                              ),
                              const SizedBox(height: 12),
                              IsyaraTactileButton(
                                label: 'Uji Panggilan Suara',
                                icon: Icons.record_voice_over_rounded,
                                backgroundColor: p.beetle,
                                shadowColor: p.outline,
                                textColor: p.onPrimary,
                                fullWidth: true,
                                onPressed: () => feelSound.emitTestAlert(
                                  SoundAlertCategory.voiceCall,
                                ),
                              ),
                              const SizedBox(height: 12),
                              IsyaraTactileButton(
                                label: 'Uji Getaran Suara Sekitar',
                                icon: Icons.graphic_eq_rounded,
                                backgroundColor: p.primary,
                                shadowColor: p.primaryShadow,
                                textColor: p.onPrimary,
                                fullWidth: true,
                                onPressed: () => feelSound.triggerMusicTestPulse(
                                  intensity: 0.90,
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
          if (_isFlashing)
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _flashController,
                builder: (context, _) {
                  final reducedMotion = MediaQuery.disableAnimationsOf(context);
                  final opacity = reducedMotion
                      ? 0.85
                      : (0.35 + 0.65 * _flashController.value);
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
            ),
        ],
      ),
    );
  }
}
