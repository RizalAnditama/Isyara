import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/bisindo_word.dart';
import '../theme/isyara_theme.dart';

/// Interactive offline Three.js WebGL renderer driving Isyara's 17-bone
/// rigged & skinned `.glb` hand model (`assets/3d/isyara_hand_rigged.glb`).
class RiggedHand3DViewer extends StatefulWidget {
  final BisindoWord word;
  final double speed;
  final bool isPlaying;
  final bool loop;
  final VoidCallback? onCycleComplete;

  const RiggedHand3DViewer({
    super.key,
    required this.word,
    this.speed = 1.0,
    this.isPlaying = true,
    this.loop = true,
    this.onCycleComplete,
  });

  static bool get isSupported {
    if (kIsWeb) return false;
    if (!(Platform.isAndroid || Platform.isIOS)) return false;
    return WebViewPlatform.instance != null;
  }

  @override
  State<RiggedHand3DViewer> createState() => _RiggedHand3DViewerState();
}

class _RiggedHand3DViewerState extends State<RiggedHand3DViewer> {
  static String? _cachedGlbBase64;

  WebViewController? _controller;
  bool _pageReady = false;
  bool _glbInjected = false;
  String _viewAngle = 'front';

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'IsyaraBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          if (msg.message == 'cycleComplete') {
            widget.onCycleComplete?.call();
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) async {
            _pageReady = true;
            await _injectGlbAndConfig();
          },
        ),
      )
      ..loadFlutterAsset('assets/3d/hand_viewer.html');

    _controller = ctrl;
  }

  Future<void> _injectGlbAndConfig() async {
    final ctrl = _controller;
    if (ctrl == null || !_pageReady) return;
    if (!_glbInjected) {
      _glbInjected = true;
      _cachedGlbBase64 ??= base64Encode(
        (await rootBundle.load('assets/3d/isyara_hand_rigged.glb'))
            .buffer
            .asUint8List(),
      );
      await ctrl.runJavaScript("window.loadHandGlbBase64('$_cachedGlbBase64');");
    }
    await _pushConfig();
  }

  Future<void> _pushConfig() async {
    final ctrl = _controller;
    if (ctrl == null || !_pageReady || !mounted) return;
    final highContrast = IsyaraPalette.of(context).isHighContrast;
    final darkMode = Theme.of(context).brightness == Brightness.dark;
    final payload = jsonEncode({
      'wordId': widget.word.id,
      'speed': widget.speed,
      'playing': widget.isPlaying,
      'loop': widget.loop,
      'highContrast': highContrast,
      'darkMode': darkMode,
      'viewAngle': _viewAngle,
    });
    await ctrl.runJavaScript('window.setSignConfig($payload);');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pushConfig();
  }

  @override
  void didUpdateWidget(covariant RiggedHand3DViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.id != widget.word.id ||
        oldWidget.speed != widget.speed ||
        oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.loop != widget.loop) {
      _pushConfig();
    }
  }

  void _toggleAngle() {
    HapticFeedback.selectionClick();
    setState(() {
      _viewAngle = _viewAngle == 'front' ? 'side45' : 'front';
    });
    _pushConfig();
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final ctrl = _controller;
    if (ctrl == null) {
      return Center(
        child: CircularProgressIndicator(color: p.secondary),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: ctrl),
        Positioned(
          top: 8,
          right: 8,
          child: Semantics(
            button: true,
            label: _viewAngle == 'front'
                ? 'Sudut 3D 45 derajat'
                : 'Sudut 3D depan',
            child: InkWell(
              onTap: _toggleAngle,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.outline, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.threed_rotation_rounded,
                      size: 16,
                      color: p.secondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _viewAngle == 'front' ? '3D Depan' : '3D 45°',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: p.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
