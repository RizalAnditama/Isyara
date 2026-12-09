import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';
import 'home_learning_path_screen.dart';
import 'kamus_isyarat_screen.dart';
import 'mode_jembatan_komunikasi_screen.dart';
import 'profil_pengguna_screen.dart';

/// Root 4-tab swipeable shell (Belajar <-> Jembatan <-> Kamus <-> Profil).
/// Swiping left/right transitions smoothly across tabs, and tapping the bottom
/// navbar animates via PageController.animateToPage.
class MainShellScreen extends StatefulWidget {
  final int initialTab;

  const MainShellScreen({super.key, this.initialTab = 0});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab.clamp(0, 3);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _animateToTab(int index) {
    final target = index.clamp(0, 3);
    if (target == _currentIndex && _pageController.hasClients) return;
    HapticFeedback.selectionClick();
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      setState(() => _currentIndex = target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const IsyaraGamifiedHeader(),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (idx) {
                  if (_currentIndex != idx) {
                    setState(() => _currentIndex = idx);
                  }
                },
                children: [
                  const HomeLearningPathScreen(embedded: true),
                  ModeJembatanKomunikasiScreen(
                    embedded: true,
                    isTabActive: _currentIndex == 1,
                  ),
                  const KamusIsyaratScreen(embedded: true),
                  const ProfilPenggunaScreen(embedded: true),
                ],
              ),
            ),
            IsyaraBottomNav(
              activeIndex: _currentIndex,
              onSelectTab: _animateToTab,
            ),
          ],
        ),
      ),
    );
  }
}
