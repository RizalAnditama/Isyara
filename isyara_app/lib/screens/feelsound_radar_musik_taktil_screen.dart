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
  int _testCycleIndex = 0;

  late AnimationController _flashController;
  Timer? _flashStopTimer;

  static const List<SoundAlertCategory> _testCycleOrder = [
    SoundAlertCategory.vehicleHorn,
    SoundAlertCategory.sirenAlarm,
    SoundAlertCategory.doorbellKnock,
    SoundAlertCategory.voiceCall,
  ];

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
      // Allow graceful fallback in headless/test environments without plugin.
      granted = true;
    }

    if (!granted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Izin mikrofon diperlukan untuk mengaktifkan Radar YAMNet.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    await feelSound.startListening();
    if (!mounted) return;
    setState(() => _isListening = feelSound.isListening);
  }

  Future<void> _triggerVibrationTest() async {
    final feelSound = context.read<FeelSoundService>();
    final category = _testCycleOrder[_testCycleIndex % _testCycleOrder.length];
    _testCycleIndex++;
    await feelSound.emitTestAlert(category);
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(p, appState.settings.hapticEnabled),
                  const SizedBox(height: 16),
                  _buildModeSwitcher(p),
                  const SizedBox(height: 16),
                  _buildActiveAlertBanner(p),
                  const SizedBox(height: 16),
                  _buildYamnetToggleButton(p),
                  const SizedBox(height: 16),
                  _buildRadarStatusCard(p, feelSound),
                  const SizedBox(height: 16),
                  _buildPrivacyLine(p),
                  const SizedBox(height: 12),
                  IsyaraTactileButton(
                    label: 'Uji Getaran',
                    icon: Icons.graphic_eq_rounded,
                    backgroundColor: p.primary,
                    shadowColor: p.primaryShadow,
                    textColor: p.onPrimary,
                    fullWidth: true,
                    onPressed: _triggerVibrationTest,
                  ),
                ],
              ),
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

  Widget _buildHeader(IsyaraPalette p, bool hapticEnabled) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IsyaraIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Kembali',
              onPressed: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 12),
            Text(
              'FeelSound',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: p.onSurface,
                  ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: hapticEnabled ? p.primaryContainer : p.surfaceContainer,
            borderRadius: BorderRadius.circular(999),
            border: p.isHighContrast
                ? Border.all(color: p.outline, width: 1.5)
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.vibration_rounded,
                size: 16,
                color: hapticEnabled ? p.onPrimaryContainer : p.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                hapticEnabled ? 'Haptic Aktif' : 'Haptic Nonaktif',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color:
                      hapticEnabled ? p.onPrimaryContainer : p.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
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
              label: 'Mode Radar Suara aktif',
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
              label: 'Pindah ke mode Musik Taktil',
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
                    'MUSIK TAKTIL',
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

    final String title = event?.title ?? 'Radar Siaga Aktif';
    final String subtitle = event == null
        ? (_isListening
            ? 'Mendengarkan sekitar secara real-time di RAM'
            : 'Ketuk salah satu kategori di bawah atau Uji Getaran')
        : '${event.hapticSignatureName} • ${event.shouldFlashScreen ? "Flash Layar" : "Tanpa Flash"}';

    return Semantics(
      liveRegion: true,
      label: '$title. $subtitle',
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border, width: 2.5),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: fg,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildYamnetToggleButton(IsyaraPalette p) {
    return IsyaraTactileButton(
      label: _isListening
          ? 'Hentikan Radar YAMNet'
          : 'Mulai Radar YAMNet',
      icon: _isListening ? Icons.mic_off_rounded : Icons.mic_rounded,
      backgroundColor: _isListening ? p.error : p.secondary,
      shadowColor: _isListening ? p.errorShadow : p.secondaryShadow,
      textColor: _isListening ? p.onError : p.onSecondary,
      fullWidth: true,
      onPressed: _toggleYamnetRadar,
    );
  }

  Widget _buildRadarStatusCard(
    IsyaraPalette p,
    FeelSoundService feelSound,
  ) {
    final rows = [
      (
        category: SoundAlertCategory.sirenAlarm,
        label: 'Sirine & Alarm',
        icon: Icons.campaign_rounded,
        color: p.error,
        signature: 'SOS Panjang',
      ),
      (
        category: SoundAlertCategory.vehicleHorn,
        label: 'Klakson Jalan',
        icon: Icons.directions_car_rounded,
        color: p.streak,
        signature: '2 Denyut Kuat',
      ),
      (
        category: SoundAlertCategory.doorbellKnock,
        label: 'Bel Pintu & Ketukan',
        icon: Icons.doorbell_rounded,
        color: p.secondary,
        signature: '3 Ketukan',
      ),
      (
        category: SoundAlertCategory.voiceCall,
        label: 'Panggilan Suara',
        icon: Icons.record_voice_over_rounded,
        color: p.beetle,
        signature: 'Getar Singkat',
      ),
    ];

    return IsyaraCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: List.generate(rows.length, (i) {
          final row = rows[i];
          final isActive = _latestEvent?.category == row.category;
          return Column(
            children: [
              Semantics(
                button: true,
                label: 'Uji getaran ${row.label}, pola ${row.signature}',
                child: InkWell(
                  borderRadius: BorderRadius.vertical(
                    top: i == 0 ? const Radius.circular(18) : Radius.zero,
                    bottom: i == rows.length - 1
                        ? const Radius.circular(18)
                        : Radius.zero,
                  ),
                  onTap: () => feelSound.emitTestAlert(row.category),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(row.icon, size: 24, color: row.color),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(color: p.onSurface),
                                ),
                                Text(
                                  'Pola: ${row.signature} • Ketuk untuk uji',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(color: p.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? p.errorContainer
                                  : p.primaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isActive ? 'Terdeteksi' : 'Siaga',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: isActive
                                    ? p.onErrorContainer
                                    : p.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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

  Widget _buildPrivacyLine(IsyaraPalette p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_rounded, size: 18, color: p.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Audio 16 kHz diproses di RAM, tidak direkam',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: p.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
