import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models/feelsound_models.dart';
import '../services/feelsound_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class FeelSoundRadarScreen extends StatelessWidget {
  const FeelSoundRadarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeelSoundShellScreen(initialPage: 0);
  }
}

class FeelSoundShellScreen extends StatefulWidget {
  final int initialPage;

  const FeelSoundShellScreen({
    super.key,
    this.initialPage = 0,
  });

  @override
  State<FeelSoundShellScreen> createState() => _FeelSoundShellScreenState();
}

class _FeelSoundShellScreenState extends State<FeelSoundShellScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const List<String> _focusModes = [
    'Semua Suara',
    'Bass & Ketukan',
    'Suara & Vokal',
  ];

  late final PageController _pageController;
  late FeelSoundService _feelSound;
  int _activePage = 0;

  StreamSubscription<FeelSoundEvent>? _eventSub;
  StreamSubscription<void>? _stateSub;
  FeelSoundEvent? _latestEvent;
  bool _isFlashing = false;
  bool _radarActive = false;
  bool _ambientActive = false;
  bool _canDrawOverlays = false;
  late String _selectedFocusMode;
  late double _sensitivity;

  late AnimationController _flashController;
  Timer? _flashStopTimer;
  Timer? _alertResetTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activePage = widget.initialPage.clamp(0, 1);
    _pageController = PageController(initialPage: _activePage);
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );

    _feelSound = context.read<FeelSoundService>();
    final appState = context.read<AppState>();
    _feelSound.setHapticEnabled(appState.settings.hapticEnabled);
    if (_feelSound.isConductiveEqEnabled !=
        appState.settings.conductiveEqEnabled) {
      unawaited(
        _feelSound.setConductiveEq(appState.settings.conductiveEqEnabled),
      );
    }

    _syncLocalFromService();
    unawaited(_refreshNativeService());

    _stateSub = _feelSound.stateStream.listen((_) {
      if (!mounted) return;
      setState(_syncLocalFromService);
    });

    _eventSub = _feelSound.eventStream.listen((event) {
      if (!mounted) return;
      _alertResetTimer?.cancel();
      setState(() {
        _latestEvent = event;
      });
      _alertResetTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        setState(() {
          _latestEvent = null;
        });
      });
      if (event.shouldFlashScreen) {
        _triggerScreenFlash();
      } else {
        _stopScreenFlash();
      }
    });
  }

  void _syncLocalFromService() {
    _radarActive = _feelSound.isRadarActive;
    _ambientActive = _feelSound.isAmbientTactileMode;
    _canDrawOverlays = _feelSound.canDrawOverlays;
    _selectedFocusMode = _feelSound.tactileFocusMode;
    _sensitivity = _feelSound.tactileSensitivity;
  }

  Future<void> _refreshNativeService() async {
    await _feelSound.syncFromNativeService();
    if (!mounted) return;
    setState(_syncLocalFromService);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshNativeService());
    }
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

  Future<bool> _ensureBackgroundPermissions() async {
    var granted = true;
    try {
      final status = await Permission.microphone.request();
      granted = status.isGranted;
    } catch (_) {
      granted = true;
    }
    if (!granted) return false;
    try {
      await Permission.notification.request();
    } catch (_) {}
    return true;
  }

  Future<void> _toggleRadar() async {
    if (_radarActive) {
      await _feelSound.setRadarActive(false);
      if (!mounted) return;
      setState(_syncLocalFromService);
      return;
    }
    if (!await _ensureBackgroundPermissions()) return;
    await _feelSound.setRadarActive(true);
    if (!mounted) return;
    setState(_syncLocalFromService);
  }

  Future<void> _toggleAmbientTactile() async {
    if (_ambientActive) {
      await _feelSound.setAmbientTactileActive(false);
      if (!mounted) return;
      setState(_syncLocalFromService);
      return;
    }
    if (!await _ensureBackgroundPermissions()) return;
    await _feelSound.setAmbientTactileActive(true);
    if (!mounted) return;
    setState(_syncLocalFromService);
  }

  void _switchToPage(int index) {
    if (index == _activePage) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    // Do NOT stop _feelSound here: active Radar Suara & Suara Taktil must keep
    // running continuously in the background until explicitly stopped by the user.
    WidgetsBinding.instance.removeObserver(this);
    _alertResetTimer?.cancel();
    _flashStopTimer?.cancel();
    _flashController.dispose();
    _eventSub?.cancel();
    _stateSub?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    _feelSound.setHapticEnabled(appState.settings.hapticEnabled);

    return Scaffold(
      backgroundColor: p.surface,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                // Fixed Header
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

                // Fixed Swipe Mode Switcher
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: _buildModeSwitcher(p),
                ),

                // Swipeable Radar Suara <-> Suara Taktil Pages
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (index) {
                      setState(() => _activePage = index);
                    },
                    children: [
                      _buildRadarTab(p),
                      _buildTactileTab(p, appState),
                    ],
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

  Widget _buildModeSwitcher(IsyaraPalette p) {
    Widget tabButton({
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: selected
                  ? BoxDecoration(
                      color: p.secondary,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: p.secondaryShadow,
                          offset: const Offset(0, 3),
                          blurRadius: 0,
                        ),
                      ],
                    )
                  : null,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected ? p.onSecondary : p.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        children: [
          tabButton(
            label: 'RADAR SUARA',
            selected: _activePage == 0,
            onTap: () => _switchToPage(0),
          ),
          const SizedBox(width: 8),
          tabButton(
            label: 'SUARA TAKTIL',
            selected: _activePage == 1,
            onTap: () => _switchToPage(1),
          ),
        ],
      ),
    );
  }

  Widget _buildRadarTab(IsyaraPalette p) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildActiveAlertBanner(p),
                if (_radarActive && !_canDrawOverlays) ...[
                  const SizedBox(height: 12),
                  _buildOverlayPermissionBanner(p),
                ],
                const SizedBox(height: 16),
                _buildRadarListCard(p),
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
            label: _radarActive ? 'Hentikan Radar' : 'Mulai Radar',
            icon: _radarActive
                ? Icons.mic_off_rounded
                : Icons.graphic_eq_rounded,
            backgroundColor: _radarActive ? p.error : p.primary,
            shadowColor: _radarActive ? p.errorShadow : p.primaryShadow,
            textColor: _radarActive ? p.onError : p.onPrimary,
            fullWidth: true,
            onPressed: _toggleRadar,
          ),
        ),
      ],
    );
  }

  Widget _buildOverlayPermissionBanner(IsyaraPalette p) {
    return IsyaraCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(Icons.layers_rounded, color: p.secondary, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Izinkan tampil di atas aplikasi lain untuk highlight layar saat aplikasi ditutup',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: p.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => _feelSound.requestOverlayPermission(),
            child: const Text('Aktifkan'),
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

    final String? micError = _radarActive ? _feelSound.lastAudioError : null;
    final String title = micError != null
        ? 'Mikrofon bermasalah'
        : (event?.title ?? (_radarActive ? 'Radar Aktif (Latar)' : 'Radar Siaga'));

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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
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
            if (_radarActive && event == null && micError == null) ...[
              const SizedBox(height: 10),
              StreamBuilder<MusicSpectrumFrame>(
                stream: _feelSound.musicStream,
                initialData: MusicSpectrumFrame.idle,
                builder: (context, snapshot) {
                  final level =
                      (snapshot.data?.subBassEnergy ?? 0.0).clamp(0.0, 1.0);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: level,
                      minHeight: 6,
                      backgroundColor: p.outline.withValues(alpha: 0.35),
                      valueColor: AlwaysStoppedAnimation<Color>(p.primaryBright),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRadarListCard(IsyaraPalette p) {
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
          final isEnabled = _feelSound.isCategoryEnabled(row.category);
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
                            _feelSound.setCategoryEnabled(row.category, enabled);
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

  Widget _buildTactileTab(IsyaraPalette p, AppState appState) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildEqualizerCard(p, _ambientActive),
                const SizedBox(height: 16),
                _buildFocusModeSelector(p),
                const SizedBox(height: 16),
                _buildSensitivityCard(p),
                const SizedBox(height: 16),
                _buildConductiveEqRow(p, appState.settings.conductiveEqEnabled),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: IsyaraTactileButton(
            label:
                _ambientActive ? 'Hentikan Suara Taktil' : 'Mulai Suara Taktil',
            icon: _ambientActive ? Icons.vibration_rounded : Icons.mic_rounded,
            backgroundColor: _ambientActive ? p.error : p.primary,
            shadowColor: _ambientActive ? p.errorShadow : p.primaryShadow,
            textColor: _ambientActive ? p.onError : p.onPrimary,
            fullWidth: true,
            onPressed: _toggleAmbientTactile,
          ),
        ),
      ],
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
                    ? 'Aktif (Latar) • Mengubah suara sekitar ke getaran'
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
                onTap: () {
                  _feelSound.setTactileFocusMode(mode);
                  setState(() => _selectedFocusMode = mode);
                },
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
            onChanged: (value) {
              _feelSound.setTactileSensitivity(value);
              setState(() => _sensitivity = value);
            },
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
                onChanged: (v) async {
                  final appState = context.read<AppState>();
                  await _feelSound.setConductiveEq(v);
                  await appState.updateSettings(
                    appState.settings.copyWith(conductiveEqEnabled: v),
                  );
                },
              ),
            ],
          ),
        ),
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
}
