import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/bisindo_word.dart';
import '../theme/isyara_theme.dart';
import 'rigged_hand_3d_viewer.dart';

/// Displays a real human BISINDO demonstration video (YouTube privacy-enhanced
/// embed) as Variant B for A/B testing against the 3D humanoid avatar.
class HumanSignVideoPlayer extends StatefulWidget {
  final BisindoWord word;
  final double height;

  const HumanSignVideoPlayer({
    super.key,
    required this.word,
    this.height = 240,
  });

  @override
  State<HumanSignVideoPlayer> createState() => _HumanSignVideoPlayerState();
}

class _HumanSignVideoPlayerState extends State<HumanSignVideoPlayer> {
  WebViewController? _controller;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    final videoId = widget.word.youtubeVideoId;
    if (!RiggedHand3DViewer.isSupported ||
        videoId == null ||
        videoId.isEmpty) {
      return;
    }

    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF16232D))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) {
              setState(() => _isLoading = false);
            }
          },
        ),
      )
      ..loadHtmlString(_buildEmbedHtml(videoId), baseUrl: 'https://www.youtube-nocookie.com');

    _controller = ctrl;
  }

  String _buildEmbedHtml(String videoId) {
    final safeId = videoId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #16232d; overflow: hidden; }
    iframe { width: 100%; height: 100%; border: 0; }
  </style>
</head>
<body>
  <iframe
    src="https://www.youtube-nocookie.com/embed/$safeId?playsinline=1&rel=0&modestbranding=1&loop=1&playlist=$safeId"
    allow="autoplay; encrypted-media; picture-in-picture"
    allowfullscreen>
  </iframe>
</body>
</html>
''';
  }

  @override
  void didUpdateWidget(covariant HumanSignVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.youtubeVideoId != widget.word.youtubeVideoId) {
      _isLoading = true;
      final vid = widget.word.youtubeVideoId;
      if (_controller != null && vid != null && vid.isNotEmpty) {
        _controller!.loadHtmlString(
          _buildEmbedHtml(vid),
          baseUrl: 'https://www.youtube-nocookie.com',
        );
      } else {
        _initController();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final vid = widget.word.youtubeVideoId;

    if (vid == null || vid.isEmpty) {
      return Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.center,
        child: Text(
          'Video belum tersedia untuk ${widget.word.label}',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: p.onSurfaceVariant,
              ),
        ),
      );
    }

    final ctrl = _controller;
    if (ctrl == null) {
      // Headless widget tests / desktop fallback card
      return Container(
        height: widget.height,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.isDark ? const Color(0xFF16232D) : const Color(0xFFE7F0FA),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.outline, width: 2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.play_circle_filled_rounded,
              size: 48,
              color: p.secondary,
            ),
            const SizedBox(height: 8),
            Text(
              'Video Manusia BISINDO: ${widget.word.label}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: p.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'ID: $vid',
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

    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            WebViewWidget(controller: ctrl),
            if (_isLoading)
              Container(
                color: p.surfaceContainer,
                alignment: Alignment.center,
                child: CircularProgressIndicator(color: p.secondary),
              ),
          ],
        ),
      ),
    );
  }
}
