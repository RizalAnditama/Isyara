import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../l10n/app_localizations.dart';
import '../models/bisindo_word.dart';
import '../models/sign_system_pack.dart';
import '../services/sign_pack_manager.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import 'rigged_hand_3d_viewer.dart';

/// Displays an offline human sign demonstration clip compressed via build-time
/// Remotion H.265/VP9 templates (`assets/videos/<signSystemId>/<conceptId>.mp4`
/// or unpacked downloaded pack file), with instant 3D Avatar fallback when unshot.
class HumanSignVideoPlayer extends StatefulWidget {
  final SignWord word;
  final double height;
  final double speed;
  final bool loop;

  const HumanSignVideoPlayer({
    super.key,
    required this.word,
    this.height = 240,
    this.speed = 1.0,
    this.loop = true,
  });

  static Future<File?> resolveLocalPackClipFile({
    required String conceptId,
    InstalledSignPack? installedPack,
  }) async {
    if (installedPack == null ||
        installedPack.isBuiltIn ||
        installedPack.localDirectoryPath == null) {
      return null;
    }
    final localMp4 = File(
      p.join(installedPack.localDirectoryPath!, 'videos', '$conceptId.mp4'),
    );
    return (await localMp4.exists()) ? localMp4 : null;
  }

  @override
  State<HumanSignVideoPlayer> createState() => _HumanSignVideoPlayerState();
}

class _HumanSignVideoPlayerState extends State<HumanSignVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isLoading = true;
  bool _clipMissing = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant HumanSignVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.conceptId != widget.word.conceptId ||
        oldWidget.word.signSystemId != widget.word.signSystemId ||
        oldWidget.word.localVideoAsset != widget.word.localVideoAsset) {
      _disposeController();
      _initController();
    } else if (_controller != null && _controller!.value.isInitialized) {
      if (oldWidget.speed != widget.speed) {
        _controller!.setPlaybackSpeed(widget.speed);
      }
      if (oldWidget.loop != widget.loop) {
        _controller!.setLooping(widget.loop);
      }
    }
  }

  Future<void> _initController() async {
    if (!RiggedHand3DViewer.isSupported) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _clipMissing = true;
        });
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _clipMissing = false;
    });

    VideoPlayerController? ctrl;
    try {
      // 1. Check downloaded pack directory first if available
      SignPackManager? packManager;
      try {
        packManager = context.read<SignPackManager>();
      } catch (_) {
        packManager = null;
      }
      final pack = packManager?.getPack(widget.word.signSystemId);
      final localMp4 = await HumanSignVideoPlayer.resolveLocalPackClipFile(
        conceptId: widget.word.conceptId,
        installedPack: pack,
      );
      if (localMp4 != null) {
        ctrl = VideoPlayerController.file(localMp4);
      }

      // 2. Otherwise probe bundled Flutter asset
      if (ctrl == null &&
          widget.word.localVideoAsset != null &&
          widget.word.localVideoAsset!.isNotEmpty) {
        await rootBundle.load(widget.word.localVideoAsset!);
        ctrl = VideoPlayerController.asset(widget.word.localVideoAsset!);
      }

      if (ctrl == null) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _clipMissing = true;
          });
        }
        return;
      }

      await ctrl.initialize();
      await ctrl.setLooping(widget.loop);
      await ctrl.setPlaybackSpeed(widget.speed);
      await ctrl.play();

      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _isLoading = false;
        _clipMissing = false;
      });
    } catch (_) {
      await ctrl?.dispose();
      if (mounted) {
        setState(() {
          _controller = null;
          _isLoading = false;
          _clipMissing = true;
        });
      }
    }
  }

  void _disposeController() {
    final ctrl = _controller;
    _controller = null;
    ctrl?.dispose();
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = IsyaraPalette.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final ctrl = _controller;

    if (_clipMissing || ctrl == null || !ctrl.value.isInitialized) {
      if (_isLoading) {
        return Container(
          height: widget.height,
          decoration: BoxDecoration(
            color: palette.surfaceContainer,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.outline, width: 2),
          ),
          alignment: Alignment.center,
          child: CircularProgressIndicator(color: palette.secondary),
        );
      }

      return Container(
        height: widget.height,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: palette.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.outline, width: 2),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              size: 36,
              color: palette.onSurfaceVariant,
            ),
            const SizedBox(height: 10),
            Text(
              '${l10n?.videoClipFallbackTitle ?? "Human sign clip not bundled"} (${widget.word.gloss})',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: palette.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: l10n?.use3dAvatarCta ?? 'Use 3D Avatar',
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  try {
                    final appState = context.read<AppState>();
                    appState.updateSettings(
                      appState.settings.copyWith(demoVariant: 'avatar_3d'),
                    );
                  } catch (_) {}
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.secondary,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: palette.secondaryShadow,
                        offset: const Offset(0, 3),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.view_in_ar_rounded,
                        size: 18,
                        color: palette.onSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n?.use3dAvatarCta ?? 'Use 3D Avatar',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: palette.onSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: ctrl.value.size.width,
            height: ctrl.value.size.height,
            child: VideoPlayer(ctrl),
          ),
        ),
      ),
    );
  }
}
